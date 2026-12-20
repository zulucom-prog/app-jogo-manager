import 'package:engine/engine.dart';
import 'package:postgres/postgres.dart';
import 'package:servidor/servidor.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

import 'apoio.dart';

void main() {
  late Pool<void> banco;
  late Handler api;
  late Partidas partidas;
  late ClienteTeste org;
  late ClienteTeste amigo;
  late int ligaId;
  late int orgId;
  late int clubeOrg;
  late int clubeAmigo;

  Future<void> montarLiga({bool completarComIa = true}) async {
    final (_, liga) = await org.chamar('POST', '/ligas', {
      'nome': 'Liga Teste',
      'quantidadeClubes': 4,
      'completarComIa': completarComIa,
    });
    ligaId = liga['id'] as int;
    final codigo = liga['codigoConvite'];
    final (_, previa) = await org.chamar('GET', '/convites/$codigo');
    clubeOrg = previa['clubes'][0]['id'] as int;
    clubeAmigo = previa['clubes'][1]['id'] as int;
    await org.chamar('POST', '/convites/$codigo/entrar', {'clubeId': clubeOrg});
    await amigo
        .chamar('POST', '/convites/$codigo/entrar', {'clubeId': clubeAmigo});
  }

  /// Executa tudo o que está vencido na fila, como o worker faria.
  Future<int> rodarWorker() async {
    final w = Worker(Fila(banco), 'teste',
        executores: {Partidas.tarefaSimular: partidas.executar});
    var n = 0;
    while (await w.executarUma()) {
      n++;
    }
    return n;
  }

  setUp(() async {
    banco = await bancoDeTesteLimpo();
    api = criarApi(banco, seguranca: Seguranca(iteracoes: 1000));
    partidas = Partidas(banco, Ligas(banco, urlApp: 'http://t'),
        esperar: (_) async {});
    org = ClienteTeste(api);
    await org.cadastrar('Organizador', 'org@x.com');
    amigo = ClienteTeste(api);
    await amigo.cadastrar('Amigo', 'amigo@x.com');
    final (_, eu) = await org.chamar('GET', '/eu');
    orgId = eu['id'] as int;
    await montarLiga();
  });
  tearDown(() => banco.close());

  test('só o organizador inicia, e só uma vez', () async {
    expect((await amigo.chamar('POST', '/ligas/$ligaId/iniciar', {})).$1, 403);
    final (st, r) = await org.chamar('POST', '/ligas/$ligaId/iniciar', {});
    expect(st, 200, reason: '$r');
    expect(r['partidas'], 12);
    expect(r['rodadas'], 6);
    expect((await org.chamar('POST', '/ligas/$ligaId/iniciar', {})).$1, 409);
    final t = await banco
        .execute("SELECT count(*) FROM tarefa WHERE tipo = 'simular_partida'");
    expect(t.first[0], 12);
    // Liga iniciada não aceita novos participantes.
    final (_, det) = await org.chamar('GET', '/ligas/$ligaId');
    final livre = (det['clubes'] as List).firstWhere((c) => c['livre'] == true);
    final novo = ClienteTeste(api);
    await novo.cadastrar('Novo', 'novo@x.com');
    expect(
        (await novo.chamar('POST', '/convites/${det['codigoConvite']}/entrar',
                {'clubeId': livre['id']}))
            .$1,
        409);
  });

  test('partidas acontecem só no horário programado', () async {
    // Rodadas a cada 60 min, com a liga iniciada há 90 min:
    // só a rodada 1 (há 30 min) já venceu.
    await partidas.iniciar(orgId, ligaId, {'intervaloMinutos': 60},
        agora: DateTime.now().subtract(const Duration(minutes: 90)));
    expect(await rodarWorker(), 2);
    final r = await banco
        .execute('SELECT rodada, estado FROM partida ORDER BY rodada, id');
    final encerradas = r.where((x) => x[1] == 'encerrada');
    expect(encerradas.map((x) => x[0]).toSet(), {1});
    expect(r.where((x) => x[1] == 'agendada'), hasLength(10));
    expect(await rodarWorker(), 0, reason: 'nada mais venceu');
  });

  test('gestor ausente joga com a última tática salva', () async {
    // O amigo salva uma tática e nunca mais aparece.
    final (_, sug) = await amigo.chamar(
        'POST', '/clubes/$clubeAmigo/tatica/sugestao', {'formacao': 'f352'});
    final tatica = {
      'formacao': 'f352',
      'titulares': sug['titulares'],
      'estilo': 'defensivo',
      'pressao': 0.2,
    };
    expect((await amigo.chamar('PUT', '/clubes/$clubeAmigo/tatica', tatica)).$1,
        200);

    await partidas.iniciar(orgId, ligaId, {'intervaloMinutos': 1},
        agora: DateTime.now().subtract(const Duration(days: 1)));
    expect(await rodarWorker(), 12, reason: 'a competição não para');

    final r = await banco.execute(
        Sql.named('SELECT mandante_id, dados FROM partida '
            'WHERE mandante_id = @c OR visitante_id = @c'),
        parameters: {'c': clubeAmigo});
    expect(r, hasLength(6));
    for (final x in r) {
      final lado = x[0] == clubeAmigo ? 'Mandante' : 'Visitante';
      final dados = x[1] as Map;
      expect(dados['origemTatica$lado'], 'gestor');
      final usada = Map<String, dynamic>.from(dados['tatica$lado'] as Map);
      expect(usada['formacao'], 'f352');
      expect(usada['estilo'], 'defensivo');
      expect(usada['titulares'], sug['titulares']);
    }
  });

  test('classificação confere com os resultados e é igual para todos',
      () async {
    await partidas.iniciar(orgId, ligaId, {'intervaloMinutos': 1},
        agora: DateTime.now().subtract(const Duration(days: 1)));
    await rodarWorker();

    // Recalcula a tabela a partir dos placares gravados.
    final esperado = <int, List<int>>{}; // clube -> [pts, j, v, e, d, gp, gc]
    for (final p in await banco.execute(
        'SELECT mandante_id, visitante_id, gols_mandante, gols_visitante FROM partida')) {
      void somar(int clube, int pro, int contra) {
        final l = esperado.putIfAbsent(clube, () => List.filled(7, 0));
        l[0] += pro > contra ? 3 : (pro == contra ? 1 : 0);
        l[1]++;
        if (pro > contra) l[2]++;
        if (pro == contra) l[3]++;
        if (pro < contra) l[4]++;
        l[5] += pro;
        l[6] += contra;
      }

      somar(p[0] as int, p[2] as int, p[3] as int);
      somar(p[1] as int, p[3] as int, p[2] as int);
    }

    final (_, tabelaOrg) =
        await org.chamar('GET', '/ligas/$ligaId/classificacao');
    final (_, tabelaAmigo) =
        await amigo.chamar('GET', '/ligas/$ligaId/classificacao');
    expect(tabelaAmigo, tabelaOrg, reason: 'mesmo estado para todos');
    expect(tabelaOrg, hasLength(4));
    for (final linha in tabelaOrg as List) {
      final e = esperado[linha['clubeId']]!;
      expect([
        linha['pontos'],
        linha['jogos'],
        linha['vitorias'],
        linha['empates'],
        linha['derrotas'],
        linha['golsPro'],
        linha['golsContra'],
      ], e);
    }
    final pontos = [for (final l in tabelaOrg) l['pontos'] as int];
    expect(pontos, [...pontos]..sort((a, b) => b - a));
  });

  test('partida pode ser reproduzida pela semente e táticas gravadas',
      () async {
    await partidas.iniciar(orgId, ligaId, {'intervaloMinutos': 1},
        agora: DateTime.now().subtract(const Duration(days: 1)));
    await rodarWorker();
    final p = (await banco.execute('SELECT id, mandante_id, visitante_id, '
            'semente, gols_mandante, gols_visitante, dados FROM partida LIMIT 1'))
        .first;
    final dados = p[6] as Map;
    final sim = SimulacaoPartida(
      mandante: await Repositorio.carregarClube(banco, p[1] as int),
      taticaMandante: Tatica.fromJson(
          Map<String, dynamic>.from(dados['taticaMandante'] as Map)),
      visitante: await Repositorio.carregarClube(banco, p[2] as int),
      taticaVisitante: Tatica.fromJson(
          Map<String, dynamic>.from(dados['taticaVisitante'] as Map)),
      semente: p[3] as int,
    )..simularAteOFim();
    expect([sim.golsMandante, sim.golsVisitante], [p[4], p[5]]);
  });

  test('executar a mesma partida duas vezes não conta em dobro', () async {
    await partidas.iniciar(orgId, ligaId, {'intervaloMinutos': 1},
        agora: DateTime.now().subtract(const Duration(days: 1)));
    final id = (await banco.execute('SELECT id FROM partida LIMIT 1')).first[0];
    final t = Tarefa(
        id: 0,
        tipo: 'simular_partida',
        dados: {'partidaId': id},
        tentativas: 1);
    await partidas.executar(t);
    await partidas.executar(t);
    final r = await banco.execute('SELECT sum(jogos) FROM classificacao');
    expect(r.first[0], 2);
  });

  test('detalhes da partida trazem lances e nomes dos atletas', () async {
    await partidas.iniciar(orgId, ligaId, {'intervaloMinutos': 1},
        agora: DateTime.now().subtract(const Duration(days: 1)));
    await rodarWorker();
    final (_, cal) = await amigo.chamar('GET', '/ligas/$ligaId/partidas');
    expect(cal['rodadas'], 6);
    final primeira = (cal['partidas'] as List).first;
    final (st, p) = await amigo.chamar('GET', '/partidas/${primeira['id']}');
    expect(st, 200);
    final eventos = p['eventos'] as List;
    expect(eventos.first['tipo'], 'inicio');
    expect(eventos.last['tipo'], 'fim');
    expect(eventos.last['placar'], [p['golsMandante'], p['golsVisitante']]);
    final comAtleta = eventos.where((e) => e['atletaId'] != null);
    for (final e in comAtleta) {
      expect(p['nomesAtletas'][e['atletaId']], isNotNull);
    }
  });

  test('sem completar com IA, só os clubes de humanos disputam', () async {
    banco.close();
    banco = await bancoDeTesteLimpo();
    api = criarApi(banco, seguranca: Seguranca(iteracoes: 1000));
    partidas = Partidas(banco, Ligas(banco, urlApp: 'http://t'),
        esperar: (_) async {});
    org = ClienteTeste(api);
    await org.cadastrar('Organizador', 'org@x.com');
    amigo = ClienteTeste(api);
    await amigo.cadastrar('Amigo', 'amigo@x.com');
    await montarLiga(completarComIa: false);
    final (st, r) = await org.chamar('POST', '/ligas/$ligaId/iniciar', {});
    expect(st, 200, reason: '$r');
    expect(r['clubes'], 2);
    expect(r['partidas'], 2);
  });
}

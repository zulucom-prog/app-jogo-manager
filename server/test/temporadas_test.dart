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
  late Temporadas temporadas;
  late ClienteTeste org;
  late ClienteTeste amigo;
  late int ligaId;
  late int orgId;
  late int clubeAmigo;

  setUp(() async {
    banco = await bancoDeTesteLimpo();
    api = criarApi(banco, seguranca: Seguranca(iteracoes: 1000));
    partidas = Partidas(banco, Ligas(banco, urlApp: 'http://t'),
        esperar: (_) async {});
    temporadas = Temporadas(banco, partidas);
    org = ClienteTeste(api);
    await org.cadastrar('Organizador', 'org@x.com');
    amigo = ClienteTeste(api);
    await amigo.cadastrar('Amigo', 'amigo@x.com');
    final (_, eu) = await org.chamar('GET', '/eu');
    orgId = eu['id'] as int;
    final (_, liga) = await org.chamar(
        'POST', '/ligas', {'nome': 'Liga Eterna', 'quantidadeClubes': 4});
    ligaId = liga['id'] as int;
    final codigo = liga['codigoConvite'];
    final (_, previa) = await org.chamar('GET', '/convites/$codigo');
    clubeAmigo = previa['clubes'][1]['id'] as int;
    await org.chamar('POST', '/convites/$codigo/entrar',
        {'clubeId': previa['clubes'][0]['id']});
    await amigo
        .chamar('POST', '/convites/$codigo/entrar', {'clubeId': clubeAmigo});
  });
  tearDown(() => banco.close());

  /// Executa o que venceu na fila (partidas e virada), como o worker.
  Future<int> rodarWorker() async {
    final w = Worker(Fila(banco), 'teste', executores: {
      Partidas.tarefaSimular: partidas.executar,
      Partidas.tarefaVirarTemporada: temporadas.virar,
    });
    var n = 0;
    while (await w.executarUma()) {
      n++;
    }
    return n;
  }

  Future<void> iniciarNoPassado() =>
      partidas.iniciar(orgId, ligaId, {'intervaloMinutos': 1},
          agora: DateTime.now().subtract(const Duration(days: 1)));

  test('limite de ausência é 25% das rodadas, arredondado para cima', () {
    expect(Inatividade.limiteDeRodadas(6), 2);
    expect(Inatividade.limiteDeRodadas(18), 5);
    expect(Inatividade.limiteDeRodadas(38), 10);
    expect(Inatividade.limiteDeRodadas(2), 1);
  });

  test('fim da temporada registra o campeão e cria a próxima sozinho',
      () async {
    final antes = {
      for (final a in await banco.execute(
          Sql.named('SELECT id, nome, idade, posicao, secundarias, atributos '
              'FROM atleta WHERE universo_id = @u'),
          parameters: {'u': ligaId}))
        a[0] as int: Repositorio.atletaDaLinha(a)
    };
    await iniciarNoPassado();
    expect(await rodarWorker(), 13, reason: '12 partidas + a virada');

    final (_, lista) = await org.chamar('GET', '/ligas/$ligaId/temporadas');
    expect(lista, hasLength(2));
    expect(lista[0]['numero'], 2);
    expect(lista[0]['estado'], 'em_andamento');
    expect(lista[1]['estado'], 'encerrada');
    final (_, final1) =
        await org.chamar('GET', '/ligas/$ligaId/classificacao?temporada=1');
    expect(lista[1]['campeao']['clube'], final1[0]['clube']);
    expect(lista[1]['campeao']['pontos'], final1[0]['pontos']);
    expect([for (final l in final1) l['jogos']], [6, 6, 6, 6]);

    // A temporada 2 começa zerada, com o calendário completo no futuro.
    final (_, atual) = await org.chamar('GET', '/ligas/$ligaId/classificacao');
    expect([for (final l in atual) l['jogos']], [0, 0, 0, 0]);
    final (_, cal) = await org.chamar('GET', '/ligas/$ligaId/partidas');
    final jogos = cal['partidas'] as List;
    expect(jogos, hasLength(12));
    expect(jogos.every((p) => p['estado'] == 'agendada'), isTrue);
    expect(
        jogos.every((p) => DateTime.parse(p['agendadaPara'] as String)
            .isAfter(DateTime.now())),
        isTrue);
    final (_, det) = await org.chamar('GET', '/ligas/$ligaId');
    expect(det['temporadaAtual'], 2);

    // Atletas um ano mais velhos, com a evolução que a semente determina.
    final semente = (await banco.execute(
            Sql.named('SELECT semente FROM universo WHERE id = @u'),
            parameters: {'u': ligaId}))
        .first[0] as int;
    for (final a in await banco.execute(
        Sql.named('SELECT id, nome, idade, posicao, secundarias, atributos '
            'FROM atleta WHERE universo_id = @u'),
        parameters: {'u': ligaId})) {
      final id = a[0] as int;
      final depois = Repositorio.atletaDaLinha(a);
      final esperado = evoluir(antes[id]!, Aleatorio.derivado(semente, 1, id));
      expect(depois.idade, antes[id]!.idade + 1);
      expect(depois.atributos.toJson(), esperado.atributos.toJson());
    }

    // Repetir a virada não cria outra temporada.
    final c1 = (await banco.execute('SELECT k.id FROM competicao k JOIN '
            'temporada t ON t.id = k.temporada_id WHERE t.numero = 1'))
        .first[0];
    await temporadas.virar(Tarefa(
        id: 0,
        tipo: Partidas.tarefaVirarTemporada,
        dados: {'competicaoId': c1},
        tentativas: 1));
    final n = await banco.execute('SELECT count(*) FROM temporada');
    expect(n.first[0], 2);
  });

  test(
      'gestor sumido: a IA assume após 25% da temporada e ele retoma ao voltar',
      () async {
    // O amigo não entra no app desde antes da primeira rodada.
    await banco.execute(
        Sql.named("UPDATE participacao SET ultima_atividade = now() - "
            "interval '2 days' WHERE clube_id = @c"),
        parameters: {'c': clubeAmigo});
    await iniciarNoPassado();
    await rodarWorker();

    // 6 rodadas: limite de 2. Nas rodadas 1 e 2 ainda é ele; da 3 em
    // diante, a IA.
    final jogos = await banco.execute(
        Sql.named('SELECT rodada, mandante_id, p.dados FROM partida p '
            'JOIN competicao k ON k.id = p.competicao_id '
            'JOIN temporada t ON t.id = k.temporada_id '
            'WHERE t.numero = 1 AND (mandante_id = @c OR visitante_id = @c) '
            'ORDER BY rodada'),
        parameters: {'c': clubeAmigo});
    for (final j in jogos) {
      final lado = j[1] == clubeAmigo ? 'Mandante' : 'Visitante';
      expect((j[2] as Map)['ia$lado'], (j[0] as int) >= 3,
          reason: 'rodada ${j[0]}');
    }
    final p = await banco.execute(
        Sql.named('SELECT estado FROM participacao WHERE clube_id = @c'),
        parameters: {'c': clubeAmigo});
    expect(p.first[0], 'ausente');
    final aud = await banco
        .execute("SELECT count(*) FROM auditoria WHERE acao = 'ia_assumiu'");
    expect(aud.first[0], 1);

    // Para os outros, o clube continua dele (não aparece como livre).
    final (_, det) = await org.chamar('GET', '/ligas/$ligaId');
    final clube =
        (det['clubes'] as List).firstWhere((c) => c['id'] == clubeAmigo);
    expect(clube['gestorAusente'], isTrue);
    expect(clube['livre'], isFalse);
    expect(clube['gestor'], 'Amigo');

    // Ele volta: retoma o clube e vê o que a IA fez (4 partidas).
    final (_, minha) = await amigo.chamar('GET', '/ligas/$ligaId');
    expect(minha['meuEstado'], 'ativo');
    expect(minha['aviso'], contains('a IA comandou seu clube em 4 partidas'));
    expect((await amigo.chamar('DELETE', '/ligas/$ligaId/aviso')).$1, 200);
    final (_, depois) = await amigo.chamar('GET', '/ligas/$ligaId');
    expect(depois['aviso'], isNull);
  });

  test('IA mexe no time dos clubes que comanda e tudo se refaz igual',
      () async {
    await iniciarNoPassado();
    await rodarWorker();
    final daIa = await banco
        .execute("SELECT count(*) FROM intervencao_partida WHERE autor = 'ia'");
    expect(daIa.first[0], greaterThan(0));
    // O organizador está ativo: a IA nunca mexe no time dele.
    final doOrg = await banco.execute(
        Sql.named(
            "SELECT count(*) FROM intervencao_partida i JOIN participacao p "
            "ON p.clube_id = i.clube_id WHERE i.autor = 'ia' AND p.usuario_id = @u"),
        parameters: {'u': orgId});
    expect(doOrg.first[0], 0);
    for (final p in await banco
        .execute("SELECT id, gols_mandante, gols_visitante FROM partida "
            "WHERE estado = 'encerrada'")) {
      final sim = await refazerPartida(banco, p[0] as int);
      expect([sim.golsMandante, sim.golsVisitante], [p[1], p[2]]);
    }
  });

  test('última rodada com jogos terminando juntos ainda vira a temporada',
      () async {
    await iniciarNoPassado();
    final todas = [
      for (final r in await banco
          .execute('SELECT id, rodada FROM partida ORDER BY rodada, id'))
        (r[0] as int, r[1] as int)
    ];
    Tarefa tarefa(int id) => Tarefa(
        id: 0,
        tipo: Partidas.tarefaSimular,
        dados: {'partidaId': id},
        tentativas: 1);
    for (final (id, rodada) in todas) {
      if (rodada < 6) await partidas.executar(tarefa(id));
    }
    // As duas partidas da última rodada, ao mesmo tempo (cada uma com sua
    // conexão), como no worker de verdade.
    // Cada uma espera a outra chegar ao mesmo ponto (até 300 ms) antes de
    // contar o que falta: sem a trava da competição, as duas contariam a
    // outra como "em andamento" e ninguém viraria a temporada.
    var chegaram = 0;
    final juntas = Partidas(banco, Ligas(banco, urlApp: 'http://t'),
        esperar: (_) async {}, antesDeContar: () async {
      chegaram++;
      for (var i = 0; i < 30 && chegaram < 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await Future.wait([
      for (final (id, rodada) in todas)
        if (rodada == 6) juntas.executar(tarefa(id)),
    ]);
    final viradas = await banco
        .execute("SELECT count(*) FROM tarefa WHERE tipo = 'virar_temporada'");
    expect(viradas.first[0], 1);
  });
}

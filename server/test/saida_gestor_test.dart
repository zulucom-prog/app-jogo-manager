import 'package:postgres/postgres.dart';
import 'package:servidor/servidor.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

import 'apoio.dart';

/// Critério de aceite: "A substituição de um gestor preserva a continuidade
/// do clube". O gestor deixa o clube no meio da temporada, a IA assume e
/// outra pessoa entra pelo convite e recebe o clube como estava.
void main() {
  late Pool<void> banco;
  late Handler api;
  late Partidas partidas;
  late ClienteTeste org;
  late ClienteTeste amigo;
  late ClienteTeste novo;
  late int ligaId;
  late int orgId;
  late String codigo;
  late int clubeOrg;
  late int clubeAmigo;
  late int clubeSoIa;

  setUp(() async {
    banco = await bancoDeTesteLimpo();
    api = criarApi(banco, seguranca: Seguranca(iteracoes: 1000));
    partidas = Partidas(banco, Ligas(banco, urlApp: 'http://t'),
        esperar: (_) async {});
    org = ClienteTeste(api);
    await org.cadastrar('Organizador', 'org@x.com');
    amigo = ClienteTeste(api);
    await amigo.cadastrar('Amigo', 'amigo@x.com');
    novo = ClienteTeste(api);
    await novo.cadastrar('Novo', 'novo@x.com');
    final (_, eu) = await org.chamar('GET', '/eu');
    orgId = eu['id'] as int;
    final (_, liga) = await org
        .chamar('POST', '/ligas', {'nome': 'Liga Viva', 'quantidadeClubes': 4});
    ligaId = liga['id'] as int;
    codigo = liga['codigoConvite'] as String;
    final (_, previa) = await org.chamar('GET', '/convites/$codigo');
    clubeOrg = previa['clubes'][0]['id'] as int;
    clubeAmigo = previa['clubes'][1]['id'] as int;
    clubeSoIa = previa['clubes'][2]['id'] as int;
    await org.chamar('POST', '/convites/$codigo/entrar', {'clubeId': clubeOrg});
    await amigo
        .chamar('POST', '/convites/$codigo/entrar', {'clubeId': clubeAmigo});
  });
  tearDown(() => banco.close());

  Future<int> rodarWorker() async {
    final w = Worker(Fila(banco), 'teste',
        executores: {Partidas.tarefaSimular: partidas.executar});
    var n = 0;
    while (await w.executarUma()) {
      n++;
    }
    return n;
  }

  /// Inicia a liga com as rodadas 1 e 2 já vencidas e o resto para amanhã.
  Future<void> iniciarComDuasRodadasJogadas() async {
    await partidas.iniciar(orgId, ligaId, {'intervaloMinutos': 1},
        agora: DateTime.now().subtract(const Duration(days: 1)));
    await banco.execute('''
      UPDATE tarefa t SET executar_em = now() + interval '1 day'
      FROM partida p
      WHERE p.id = (t.dados->>'partidaId')::bigint AND p.rodada >= 3
    ''');
    expect(await rodarWorker(), 4, reason: '2 rodadas de 2 jogos');
  }

  Future<Map<String, dynamic>> linhaDaTabela(int clubeId) async {
    final (_, tabela) = await org.chamar('GET', '/ligas/$ligaId/classificacao');
    return (tabela as List)
        .cast<Map<String, dynamic>>()
        .firstWhere((l) => l['clubeId'] == clubeId);
  }

  test('liga em andamento: só clubes deixados por um gestor ficam livres',
      () async {
    await iniciarComDuasRodadasJogadas();
    final (_, previa) = await novo.chamar('GET', '/convites/$codigo');
    expect(previa['estado'], 'em_andamento');
    expect(
        (previa['clubes'] as List).where((c) => c['livre'] == true), isEmpty);
    final (st, erro) = await novo
        .chamar('POST', '/convites/$codigo/entrar', {'clubeId': clubeSoIa});
    expect(st, 409);
    expect(erro['erro'],
        contains('Só é possível assumir um clube que o gestor deixou'));
  });

  test('gestor sai, a IA joga, e o novo gestor recebe o clube como estava',
      () async {
    // O amigo monta uma tática própria antes de sair.
    final (_, tatica) = await amigo.chamar('GET', '/clubes/$clubeAmigo/tatica');
    final minha = {
      'formacao': tatica['formacao'],
      'titulares': tatica['titulares'],
      'estilo': 'ofensivo',
      'pressao': 0.8,
    };
    expect((await amigo.chamar('PUT', '/clubes/$clubeAmigo/tatica', minha)).$1,
        200);
    await iniciarComDuasRodadasJogadas();

    final (_, elencoAntes) =
        await org.chamar('GET', '/clubes/$clubeAmigo/elenco');
    final tabelaAntes = await linhaDaTabela(clubeAmigo);
    expect(tabelaAntes['jogos'], 2);

    // Sai.
    final (st, saida) = await amigo.chamar('POST', '/ligas/$ligaId/sair');
    expect(st, 200);
    expect(saida['clubeId'], clubeAmigo);
    expect((await amigo.chamar('GET', '/ligas/$ligaId')).$1, 404);
    final (_, ligasDoAmigo) = await amigo.chamar('GET', '/ligas');
    expect(ligasDoAmigo, isEmpty);
    expect((await amigo.chamar('GET', '/clubes/$clubeAmigo/tatica')).$1, 403);

    // Para todos, o clube aparece com a IA e livre no convite.
    final (_, det) = await org.chamar('GET', '/ligas/$ligaId');
    final clube =
        (det['clubes'] as List).firstWhere((c) => c['id'] == clubeAmigo);
    expect(clube['controlador'], 'ia');
    expect(clube['gestor'], isNull);
    expect(clube['livre'], isTrue);

    // A competição não para: a rodada 3 é jogada com a IA no comando.
    await banco.execute('''
      UPDATE tarefa t SET executar_em = now()
      FROM partida p
      WHERE p.id = (t.dados->>'partidaId')::bigint AND p.rodada = 3
    ''');
    expect(await rodarWorker(), 2);
    final r3 = await banco.execute(
        Sql.named('SELECT mandante_id, dados FROM partida '
            'WHERE rodada = 3 AND (mandante_id = @c OR visitante_id = @c)'),
        parameters: {'c': clubeAmigo});
    final lado = r3.first[0] == clubeAmigo ? 'Mandante' : 'Visitante';
    expect((r3.first[1] as Map)['ia$lado'], isTrue);

    // Outra pessoa assume pelo convite, com a liga em andamento.
    final (stNovo, entrou) = await novo
        .chamar('POST', '/convites/$codigo/entrar', {'clubeId': clubeAmigo});
    expect(stNovo, 200, reason: '$entrou');
    final (_, minhaLiga) = await novo.chamar('GET', '/ligas/$ligaId');
    expect(minhaLiga['meuClubeId'], clubeAmigo);

    // Mesmo elenco, mesmo saldo, mesma tática e a campanha continua.
    final (_, elencoDepois) =
        await novo.chamar('GET', '/clubes/$clubeAmigo/elenco');
    expect(elencoDepois['saldo'], elencoAntes['saldo']);
    expect([for (final a in elencoDepois['atletas']) a['id']],
        [for (final a in elencoAntes['atletas']) a['id']]);
    final (_, taticaDepois) =
        await novo.chamar('GET', '/clubes/$clubeAmigo/tatica');
    expect(taticaDepois['estilo'], 'ofensivo');
    expect(taticaDepois['pressao'], 0.8);
    final tabelaDepois = await linhaDaTabela(clubeAmigo);
    expect(tabelaDepois['jogos'], 3);

    // Da rodada 4 em diante, o clube é do novo gestor (não da IA).
    await banco.execute('''
      UPDATE tarefa SET executar_em = now()
      WHERE tipo = '${Partidas.tarefaSimular}' AND estado = 'pendente'
    ''');
    await rodarWorker();
    final depois = await banco.execute(
        Sql.named('SELECT rodada, mandante_id, dados FROM partida '
            'WHERE rodada >= 4 AND (mandante_id = @c OR visitante_id = @c)'),
        parameters: {'c': clubeAmigo});
    expect(depois, hasLength(3));
    for (final p in depois) {
      final l = p[1] == clubeAmigo ? 'Mandante' : 'Visitante';
      expect((p[2] as Map)['ia$l'], isFalse, reason: 'rodada ${p[0]}');
    }
    expect((await linhaDaTabela(clubeAmigo))['jogos'], 6);

    // Tudo fica registrado.
    final aud = await banco
        .execute("SELECT acao FROM auditoria WHERE acao IN ('deixar_clube', "
            "'assumir_clube') ORDER BY id");
    expect([for (final a in aud) a[0]],
        ['assumir_clube', 'assumir_clube', 'deixar_clube', 'assumir_clube']);
  });

  test('quem saiu pode voltar à liga e assumir um clube livre', () async {
    await iniciarComDuasRodadasJogadas();
    expect((await amigo.chamar('POST', '/ligas/$ligaId/sair')).$1, 200);
    final (st, _) = await amigo
        .chamar('POST', '/convites/$codigo/entrar', {'clubeId': clubeAmigo});
    expect(st, 200);
    final hist = await banco.execute(
      Sql.named('SELECT estado FROM participacao p JOIN usuario u '
          "ON u.id = p.usuario_id WHERE u.nome = 'Amigo' ORDER BY p.id"),
    );
    expect([for (final h in hist) h[0]], ['abandonou', 'ativo']);
  });

  test('organizador que deixa o clube continua vendo e organizando a liga',
      () async {
    expect((await org.chamar('POST', '/ligas/$ligaId/sair')).$1, 200);
    final (st, det) = await org.chamar('GET', '/ligas/$ligaId');
    expect(st, 200);
    expect(det['meuClubeId'], isNull);
    expect(det['souOrganizador'], isTrue);
    // Antes do início, o clube volta a ser um clube livre comum.
    final c = (det['clubes'] as List).firstWhere((c) => c['id'] == clubeOrg);
    expect(c['livre'], isTrue);
  });

  test('sair sem ter clube na liga dá 404', () async {
    expect((await novo.chamar('POST', '/ligas/$ligaId/sair')).$1, 404);
  });
}

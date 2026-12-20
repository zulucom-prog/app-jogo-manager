import 'dart:async';
import 'dart:convert';

import 'package:engine/engine.dart';
import 'package:postgres/postgres.dart';
import 'package:servidor/servidor.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:test/test.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'apoio.dart';

void main() {
  late Pool<void> banco;
  late Handler api;
  late ClienteTeste org;
  late ClienteTeste amigo;
  late int ligaId;
  late int orgId;
  late int clubeOrg;

  setUp(() async {
    banco = await bancoDeTesteLimpo();
    api = criarApi(banco, seguranca: Seguranca(iteracoes: 1000));
    org = ClienteTeste(api);
    await org.cadastrar('Organizador', 'org@x.com');
    amigo = ClienteTeste(api);
    await amigo.cadastrar('Amigo', 'amigo@x.com');
    final (_, eu) = await org.chamar('GET', '/eu');
    orgId = eu['id'] as int;
    final (_, liga) = await org.chamar('POST', '/ligas', {
      'nome': 'Liga Ao Vivo',
      'quantidadeClubes': 4,
    });
    ligaId = liga['id'] as int;
    final codigo = liga['codigoConvite'];
    final (_, previa) = await org.chamar('GET', '/convites/$codigo');
    clubeOrg = previa['clubes'][0]['id'] as int;
    await org.chamar('POST', '/convites/$codigo/entrar', {'clubeId': clubeOrg});
    await amigo.chamar('POST', '/convites/$codigo/entrar',
        {'clubeId': previa['clubes'][1]['id']});
  });
  tearDown(() => banco.close());

  Partidas criarPartidas([Future<void> Function(Duration)? esperar]) =>
      Partidas(banco, Ligas(banco, urlApp: 'http://t'),
          esperar: esperar ?? (_) async {});

  /// Inicia a liga e devolve uma partida do clube do organizador contra um
  /// clube da IA (o amigo não joga nela).
  Future<int> iniciarEPegarPartida(Partidas partidas) async {
    await partidas.iniciar(orgId, ligaId, {'intervaloMinutos': 1},
        agora: DateTime.now().subtract(const Duration(days: 1)));
    final r = await banco.execute(
      Sql.named('''
        SELECT p.id FROM partida p
        WHERE (p.mandante_id = @c OR p.visitante_id = @c)
          AND NOT EXISTS (SELECT 1 FROM participacao pa
            WHERE pa.clube_id IN (p.mandante_id, p.visitante_id)
              AND pa.clube_id <> @c)
        ORDER BY p.rodada LIMIT 1
      '''),
      parameters: {'c': clubeOrg},
    );
    return r.first[0] as int;
  }

  Tarefa tarefaDe(int partidaId) => Tarefa(
      id: 0,
      tipo: Partidas.tarefaSimular,
      dados: {'partidaId': partidaId},
      tentativas: 1);

  /// Refaz a partida do zero com as intervenções aplicadas gravadas.
  Future<SimulacaoPartida> refazer(int partidaId) async {
    final p = (await banco.execute(
            Sql.named('SELECT mandante_id, visitante_id, semente, dados '
                'FROM partida WHERE id = @id'),
            parameters: {'id': partidaId}))
        .first;
    final dados = p[3] as Map;
    final sim = SimulacaoPartida(
      mandante: await Repositorio.carregarClube(banco, p[0] as int),
      taticaMandante: Tatica.fromJson(
          Map<String, dynamic>.from(dados['taticaMandante'] as Map)),
      visitante: await Repositorio.carregarClube(banco, p[1] as int),
      taticaVisitante: Tatica.fromJson(
          Map<String, dynamic>.from(dados['taticaVisitante'] as Map)),
      semente: p[2] as int,
    );
    final aplicadas = await banco.execute(
        Sql.named('SELECT lado, dados, minuto_aplicada FROM '
            "intervencao_partida WHERE partida_id = @p AND estado = 'aplicada' "
            'ORDER BY minuto_aplicada, id'),
        parameters: {'p': partidaId});
    var k = 0;
    while (!sim.terminou) {
      while (k < aplicadas.length && aplicadas[k][2] == sim.minuto) {
        sim.intervir(
            Lado.values.byName(aplicadas[k][0] as String),
            Intervencao.fromJson(
                Map<String, dynamic>.from(aplicadas[k][1] as Map)));
        k++;
      }
      sim.proximoMinuto();
    }
    return sim;
  }

  test('duração da partida: padrão de 9 min e modo de teste cabe no intervalo',
      () async {
    final (st, _) = await org.chamar('POST', '/ligas', {
      'nome': 'Liga Longa',
      'quantidadeClubes': 4,
      'duracaoPartidaMinutos': 61,
    });
    expect(st, 400);
    final (_, det) = await org.chamar('GET', '/ligas/$ligaId');
    expect(det['configuracao']['duracaoPartidaMinutos'], 5);
    await criarPartidas().iniciar(orgId, ligaId, {'intervaloMinutos': 1});
    final r =
        await banco.execute('SELECT DISTINCT duracao_segundos FROM partida');
    expect(r.single[0], 48, reason: '80% de 1 minuto');
  });

  test('gestor mexe no time durante o jogo e vale no minuto seguinte',
      () async {
    late int partidaId;
    String? meuLado;
    Map<String, dynamic>? meio;
    var minutoDoPedido = -1;
    final partidas = criarPartidas((_) async {
      final (_, r) = await org.chamar('GET', '/partidas/$partidaId/ao-vivo');
      if (r['minuto'] != 30) return;
      meio = r as Map<String, dynamic>;
      meuLado = r['meuLado'] as String;
      final sit = r['situacao'][meuLado] as Map;
      final sai = (sit['emCampo'] as List)[10];
      final entra = (sit['reservas'] as List).first;
      minutoDoPedido = r['minuto'] as int;
      expect(
          (await org.chamar('POST', '/partidas/$partidaId/intervencoes',
                  {'tipo': 'substituicao', 'sai': sai, 'entra': entra}))
              .$1,
          202);
      await org.chamar('POST', '/partidas/$partidaId/intervencoes',
          {'tipo': 'tatica', 'estilo': 'ofensivo', 'pressao': 0.9});
      // Pedido impossível: quem acabou de sair não volta.
      await org.chamar('POST', '/partidas/$partidaId/intervencoes',
          {'tipo': 'substituicao', 'sai': entra, 'entra': sai});
    });
    partidaId = await iniciarEPegarPartida(partidas);

    // Antes do jogo não dá para intervir.
    expect(
        (await org.chamar('POST', '/partidas/$partidaId/intervencoes',
                {'tipo': 'tatica', 'estilo': 'ofensivo'}))
            .$1,
        409);
    await partidas.executar(tarefaDe(partidaId));

    expect(meio!['estado'], 'ao_vivo');
    expect(meio!['nomesAtletas'], isNotEmpty);
    expect((meio!['eventos'] as List).first['tipo'], 'inicio');

    final (_, fim) = await org.chamar('GET', '/partidas/$partidaId/ao-vivo');
    expect(fim['estado'], 'encerrada');
    expect(fim['minuto'], 90);
    final pedidos = fim['meusPedidos'] as List;
    expect(
        pedidos.map((p) => p['estado']), ['aplicada', 'aplicada', 'recusada']);
    expect(pedidos[0]['minutoAplicada'], minutoDoPedido);
    expect(pedidos[2]['motivo'], contains('já saiu'));
    final sub =
        (fim['eventos'] as List).firstWhere((e) => e['tipo'] == 'substituicao');
    expect(sub['minuto'], minutoDoPedido);
    expect(sub['lado'], meuLado);
    final sitFinal = fim['situacao'][meuLado] as Map;
    expect(sitFinal['estilo'], 'ofensivo');
    expect(sitFinal['substituicoes'], 1);

    // A partida inteira se refaz igual a partir da semente + intervenções.
    final sim = await refazer(partidaId);
    expect([sim.golsMandante, sim.golsVisitante],
        [fim['golsMandante'], fim['golsVisitante']]);
    final gravados = await banco.execute(
        Sql.named('SELECT count(*) FROM evento_partida WHERE partida_id = @p'),
        parameters: {'p': partidaId});
    expect(gravados.first[0], sim.eventos.length);

    // Depois do apito final também não.
    expect(
        (await org.chamar('POST', '/partidas/$partidaId/intervencoes',
                {'tipo': 'tatica', 'estilo': 'ofensivo'}))
            .$1,
        409);
  });

  test('só o gestor de um dos clubes pode intervir; pedido torto é 400',
      () async {
    var feito = false;
    late int partidaId;
    final partidas = criarPartidas((_) async {
      if (feito) return;
      feito = true;
      expect(
          (await amigo.chamar('POST', '/partidas/$partidaId/intervencoes',
                  {'tipo': 'tatica', 'estilo': 'ofensivo'}))
              .$1,
          403);
      expect(
          (await org.chamar('POST', '/partidas/$partidaId/intervencoes',
                  {'tipo': 'voar'}))
              .$1,
          400);
      // O amigo pode assistir, mas não tem lado nem pedidos.
      final (st, r) = await amigo.chamar('GET', '/partidas/$partidaId/ao-vivo');
      expect(st, 200);
      expect(r['meuLado'], isNull);
      expect(r['meusPedidos'], isEmpty);
    });
    partidaId = await iniciarEPegarPartida(partidas);
    await partidas.executar(tarefaDe(partidaId));
    expect(feito, isTrue);
  });

  test('se o worker cair no meio, a partida continua igual de onde parou',
      () async {
    late int partidaId;
    var chamadas = 0;
    final queda = criarPartidas((_) async {
      chamadas++;
      if (chamadas == 20) {
        final (_, r) = await org.chamar('GET', '/partidas/$partidaId/ao-vivo');
        final sit = r['situacao'][r['meuLado']] as Map;
        await org.chamar('POST', '/partidas/$partidaId/intervencoes', {
          'tipo': 'substituicao',
          'sai': (sit['emCampo'] as List)[9],
          'entra': (sit['reservas'] as List).last,
        });
      }
      if (chamadas == 40) throw StateError('worker caiu');
    });
    partidaId = await iniciarEPegarPartida(queda);
    await expectLater(queda.executar(tarefaDe(partidaId)), throwsStateError);
    final meio = (await banco.execute(
            Sql.named('SELECT estado, minuto_atual FROM partida WHERE id = @p'),
            parameters: {'p': partidaId}))
        .first;
    expect(meio, ['ao_vivo', 39]);

    await criarPartidas().executar(tarefaDe(partidaId));
    final (_, fim) = await org.chamar('GET', '/partidas/$partidaId/ao-vivo');
    expect(fim['estado'], 'encerrada');
    final seqs = [for (final e in fim['eventos'] as List) e['sequencia']];
    expect(seqs, List.generate(seqs.length, (i) => i), reason: 'sem buracos');
    final sim = await refazer(partidaId);
    expect(
        sim.estatisticas(Lado.mandante).substituicoes +
            sim.estatisticas(Lado.visitante).substituicoes,
        1);
    expect([sim.golsMandante, sim.golsVisitante],
        [fim['golsMandante'], fim['golsVisitante']]);
    expect(seqs.length, sim.eventos.length);
    final cls = await banco.execute('SELECT sum(jogos) FROM classificacao');
    expect(cls.first[0], 2, reason: 'contou uma vez só');
  });

  test('WebSocket transmite a partida do começo ao apito final', () async {
    final partidas = criarPartidas(
        (_) => Future<void>.delayed(const Duration(milliseconds: 60)));
    final partidaId = await iniciarEPegarPartida(partidas);
    final servidor = await io.serve(api, 'localhost', 0);
    addTearDown(() => servidor.close(force: true));
    final base =
        'ws://localhost:${servidor.port}/partidas/$partidaId/ao-vivo/ws';

    // Token inválido não conecta.
    final ruim = WebSocketChannel.connect(Uri.parse('$base?token=xyz'));
    await expectLater(ruim.ready, throwsA(anything));

    final ws = WebSocketChannel.connect(Uri.parse('$base?token=${org.token}'));
    await ws.ready;
    final jogo = partidas.executar(tarefaDe(partidaId));
    final mensagens = [
      await for (final m in ws.stream.timeout(const Duration(seconds: 30)))
        jsonDecode(m as String) as Map<String, dynamic>
    ];
    await jogo;

    expect(mensagens.first['nomesAtletas'], isNotEmpty);
    expect(mensagens.last['estado'], 'encerrada');
    expect(
        mensagens.where((m) => m['estado'] == 'ao_vivo').length, greaterThan(5),
        reason: 'acompanhou minuto a minuto');
    final seqs = [
      for (final m in mensagens)
        for (final e in m['eventos'] as List) e['sequencia']
    ];
    expect(seqs, List.generate(seqs.length, (i) => i),
        reason: 'cada lance chega uma vez, em ordem');
    final total = await banco.execute(
        Sql.named('SELECT count(*) FROM evento_partida WHERE partida_id = @p'),
        parameters: {'p': partidaId});
    expect(seqs.length, total.first[0]);
  });

  test('antes do jogo o WebSocket não repete mensagens iguais', () async {
    final partidaId = await iniciarEPegarPartida(criarPartidas());
    final servidor = await io.serve(api, 'localhost', 0);
    addTearDown(() => servidor.close(force: true));
    final ws = WebSocketChannel.connect(Uri.parse('ws://localhost:'
        '${servidor.port}/partidas/$partidaId/ao-vivo/ws?token=${org.token}'));
    final recebidas = <Object?>[];
    final assinatura = ws.stream.listen(recebidas.add);
    await Future<void>.delayed(const Duration(milliseconds: 1800));
    await assinatura.cancel();
    expect(recebidas, hasLength(1));
    expect(jsonDecode(recebidas.single as String)['estado'], 'agendada');
  });
}

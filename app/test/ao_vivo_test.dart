import 'dart:async';
import 'dart:convert';

import 'package:app_futebol/src/cliente_api.dart';
import 'package:app_futebol/src/telas/tela_ao_vivo.dart';
import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final clubes = Gerador(1).liga(2, minimo: 66, maximo: 70);
  final casa = clubes[0];
  final fora = clubes[1];
  final sim = SimulacaoPartida(
    mandante: casa,
    taticaMandante: escalarAutomaticamente(casa, Formacao.f442),
    visitante: fora,
    taticaVisitante: escalarAutomaticamente(fora, Formacao.f433),
    semente: 9,
  );
  for (var i = 0; i < 30; i++) {
    sim.proximoMinuto();
  }
  Map<String, dynamic> situacao() => {
    'minuto': sim.minuto,
    'posse': sim.posse?.name,
    'mandante': sim.situacao(Lado.mandante),
    'visitante': sim.situacao(Lado.visitante),
  };
  final nomes = {
    for (final a in [...casa.elenco, ...fora.elenco]) a.id: a.nome,
  };
  final posicoes = {
    for (final a in [...casa.elenco, ...fora.elenco]) a.id: a.posicao.name,
  };

  Map<String, dynamic> mensagem({
    String estado = 'ao_vivo',
    String? meuLado = 'mandante',
    int gm = 0,
    List<Map<String, dynamic>> eventos = const [],
    List<Map<String, dynamic>> pedidos = const [],
    bool primeira = false,
  }) => {
    'id': 7,
    'rodada': 1,
    'estado': estado,
    'minuto': estado == 'encerrada' ? 90 : sim.minuto,
    'golsMandante': gm,
    'golsVisitante': 0,
    'mandanteId': 1,
    'mandante': 'Vale Verde',
    'visitanteId': 2,
    'visitante': 'Porto Alto',
    'agendadaPara': '2026-12-21T00:00:00Z',
    'duracaoSegundos': 540,
    'situacao': situacao(),
    'meuLado': meuLado,
    'eventos': eventos,
    'proximaSequencia': 0,
    'meusPedidos': pedidos,
    if (primeira) 'nomesAtletas': nomes,
    if (primeira) 'posicoesAtletas': posicoes,
  };

  late StreamController<Map<String, dynamic>> fonte;
  late List<Map<String, dynamic>> enviados;

  Future<void> abrir(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    fonte = StreamController();
    enviados = [];
    final api = ClienteApi(
      'http://t',
      cliente: MockClient((req) async {
        enviados.add(jsonDecode(req.body) as Map<String, dynamic>);
        return http.Response(
          jsonEncode({'id': 50 + enviados.length, 'estado': 'pendente'}),
          202,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: TelaAoVivo(api: api, partidaId: 7, fonte: () => fonte.stream),
      ),
    );
  }

  testWidgets('mostra placar, relógio, campo e lances que vão chegando', (
    tester,
  ) async {
    await abrir(tester);
    fonte.add(
      mensagem(
        primeira: true,
        eventos: [
          {
            'sequencia': 0,
            'minuto': 0,
            'tipo': 'inicio',
            'placar': [0, 0],
          },
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('0 x 0'), findsOneWidget);
    expect(find.text("30'"), findsOneWidget);
    expect(find.byKey(const Key('campo-ao-vivo')), findsOneWidget);
    expect(find.byKey(const Key('bola')), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('jogador-'),
      ),
      findsNWidgets(22),
    );

    final artilheiro = sim.emCampo(Lado.mandante)[10]!;
    fonte.add(
      mensagem(
        gm: 1,
        eventos: [
          {
            'sequencia': 5,
            'minuto': 31,
            'tipo': 'gol',
            'lado': 'mandante',
            'atletaId': artilheiro,
            'zona': 17,
            'placar': [1, 0],
          },
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 x 0'), findsOneWidget);
    expect(
      find.text('Gol ${nomes[artilheiro]} (Vale Verde) · 1 x 0'),
      findsOneWidget,
    );
  });

  testWidgets('gestor faz substituição e é avisado quando ela vale', (
    tester,
  ) async {
    await abrir(tester);
    fonte.add(mensagem(primeira: true));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('botao-mexer-no-time')));
    await tester.pumpAndSettle();
    final sai = sim.emCampo(Lado.mandante)[9]!;
    final entra =
        (sim.situacao(Lado.mandante)['reservas'] as List).first as String;
    expect(
      find.text('Escolha quem sai e quem entra (0 de 5 feitas)'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(Key('atleta-$sai')));
    await tester.tap(find.byKey(Key('atleta-$entra')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('botao-confirmar-substituicao')));
    await tester.pumpAndSettle();

    expect(enviados, [
      {'tipo': 'substituicao', 'sai': sai, 'entra': entra},
    ]);
    expect(
      find.textContaining('vale a partir do próximo minuto'),
      findsOneWidget,
    );

    fonte.add(
      mensagem(
        pedidos: [
          {
            'id': 51,
            'pedido': enviados.first,
            'estado': 'aplicada',
            'minutoAplicada': 31,
            'motivo': null,
          },
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Mudança feita no minuto 31'), findsOneWidget);
  });

  testWidgets('mudança tática manda só o que mudou; recusa mostra o motivo', (
    tester,
  ) async {
    await abrir(tester);
    fonte.add(mensagem(primeira: true));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('botao-mexer-no-time')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tática'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ofensivo'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('botao-aplicar-tatica')));
    await tester.pumpAndSettle();
    expect(enviados, [
      {'tipo': 'tatica', 'estilo': 'ofensivo'},
    ]);

    fonte.add(
      mensagem(
        pedidos: [
          {
            'id': 51,
            'pedido': enviados.first,
            'estado': 'recusada',
            'minutoAplicada': null,
            'motivo': 'A partida já terminou',
          },
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pedido recusado: A partida já terminou'), findsOneWidget);
  });

  testWidgets('quem só assiste não vê o painel; fim de jogo encerra', (
    tester,
  ) async {
    await abrir(tester);
    fonte.add(mensagem(primeira: true, meuLado: null));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('botao-mexer-no-time')), findsNothing);
    fonte.add(mensagem(estado: 'encerrada', meuLado: 'mandante'));
    await tester.pumpAndSettle();
    expect(find.text('Fim de jogo'), findsOneWidget);
    expect(find.byKey(const Key('botao-mexer-no-time')), findsNothing);
  });

  test('endereço do WebSocket leva o token', () {
    final api = ClienteApi('http://localhost:8080')..token = 'abc';
    expect(
      api.enderecoAoVivo(7).toString(),
      'ws://localhost:8080/partidas/7/ao-vivo/ws?token=abc',
    );
  });
}

import 'dart:convert';

import 'package:app_futebol/src/cliente_api.dart';
import 'package:app_futebol/src/formato.dart';
import 'package:app_futebol/src/telas/tela_campeonato.dart';
import 'package:app_futebol/src/telas/tela_liga.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

/// Servidor falso de uma liga com 2 clubes que começa "aguardando".
class LigaFalsa {
  String estado = 'aguardando';
  String? aviso;
  final pedidos = <String>[];
  Map<String, dynamic>? corpoInicio;

  late final cliente = MockClient((req) async {
    pedidos.add('${req.method} ${req.url.path}');
    http.Response json(Object o, [int s = 200]) => http.Response(
      jsonEncode(o),
      s,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
    switch ('${req.method} ${req.url.path}') {
      case 'GET /ligas/9':
        return json({
          'id': 9,
          'nome': 'Liga dos Amigos',
          'estado': estado,
          'organizador': 'Telmo',
          'souOrganizador': true,
          'codigoConvite': 'ABC234',
          'linkConvite': 'http://app/#/convite/ABC234',
          'configuracao': {
            'quantidadeClubes': 2,
            'completarComIa': true,
            'saldoInicial': 20000000,
            'diasDaSemana': [3, 7],
            'horario': '21:00',
          },
          'meuClubeId': 1,
          'meuEstado': 'ativo',
          'aviso': aviso,
          'temporadaAtual': estado == 'aguardando' ? null : 2,
          'clubes': [
            {
              'id': 1,
              'nome': 'Vale Verde',
              'nivel': 70.0,
              'controlador': 'humano',
              'gestor': 'Telmo',
            },
            {
              'id': 2,
              'nome': 'Porto Alto',
              'nivel': 66.0,
              'controlador': 'humano',
              'gestor': 'Ana',
              'gestorAusente': true,
            },
          ],
        });
      case 'DELETE /ligas/9/aviso':
        aviso = null;
        return json({'ok': true});
      case 'GET /ligas/9/temporadas':
        return json([
          {'numero': 2, 'estado': 'em_andamento', 'campeao': null},
          {
            'numero': 1,
            'estado': 'encerrada',
            'campeao': {'clubeId': 2, 'clube': 'Porto Alto', 'pontos': 13},
          },
        ]);
      case 'POST /ligas/9/iniciar':
        corpoInicio = jsonDecode(req.body) as Map<String, dynamic>;
        estado = 'em_andamento';
        return json({
          'competicaoId': 1,
          'clubes': 2,
          'rodadas': 2,
          'partidas': 2,
          'primeiraRodada': '2026-12-21T00:00:00.000Z',
        });
      case 'GET /ligas/9/classificacao':
        if (req.url.queryParameters['temporada'] == '1') {
          return json([
            {
              'posicao': 1,
              'clubeId': 2,
              'clube': 'Porto Alto',
              'pontos': 13,
              'jogos': 6,
              'vitorias': 4,
              'empates': 1,
              'derrotas': 1,
              'golsPro': 9,
              'golsContra': 4,
              'saldo': 5,
              'controlador': 'humano',
            },
          ]);
        }
        return json([
          {
            'posicao': 1,
            'clubeId': 1,
            'clube': 'Vale Verde',
            'pontos': 3,
            'jogos': 1,
            'vitorias': 1,
            'empates': 0,
            'derrotas': 0,
            'golsPro': 2,
            'golsContra': 1,
            'saldo': 1,
            'controlador': 'humano',
          },
          {
            'posicao': 2,
            'clubeId': 2,
            'clube': 'Porto Alto',
            'pontos': 0,
            'jogos': 1,
            'vitorias': 0,
            'empates': 0,
            'derrotas': 1,
            'golsPro': 1,
            'golsContra': 2,
            'saldo': -1,
            'controlador': 'ia',
          },
        ]);
      case 'GET /ligas/9/partidas':
        return json({
          'rodadas': 2,
          'partidas': [
            _partida(10, 1, 'encerrada', 2, 1),
            _partida(11, 2, 'agendada', null, null),
          ],
        });
      case 'GET /partidas/10':
        return json({
          ..._partida(10, 1, 'encerrada', 2, 1),
          'estatisticas': {
            'mandante': {
              'minutosDePosse': 55,
              'finalizacoes': 12,
              'faltas': 10,
              'amarelos': 1,
              'vermelhos': 0,
            },
            'visitante': {
              'minutosDePosse': 45,
              'finalizacoes': 8,
              'faltas': 14,
              'amarelos': 2,
              'vermelhos': 0,
            },
          },
          'eventos': [
            {
              'minuto': 0,
              'tipo': 'inicio',
              'placar': [0, 0],
            },
            {
              'minuto': 23,
              'tipo': 'gol',
              'lado': 'mandante',
              'atletaId': 501,
              'placar': [1, 0],
            },
            {
              'minuto': 90,
              'tipo': 'fim',
              'placar': [2, 1],
            },
          ],
          'nomesAtletas': {'501': 'Joca Andrade'},
        });
    }
    return json({'erro': 'rota inesperada no teste'}, 500);
  });

  static Map<String, dynamic> _partida(
    int id,
    int rodada,
    String estado,
    int? gm,
    int? gv,
  ) => {
    'id': id,
    'rodada': rodada,
    'agendadaPara': rodada == 1
        ? '2026-12-21T00:00:00.000Z'
        : '2026-12-24T00:00:00.000Z',
    'estado': estado,
    'golsMandante': gm,
    'golsVisitante': gv,
    'mandanteId': rodada == 1 ? 1 : 2,
    'mandante': rodada == 1 ? 'Vale Verde' : 'Porto Alto',
    'visitanteId': rodada == 1 ? 2 : 1,
    'visitante': rodada == 1 ? 'Porto Alto' : 'Vale Verde',
  };
}

void main() {
  testWidgets('organizador inicia a liga em modo de teste', (tester) async {
    final s = LigaFalsa();
    final api = ClienteApi('http://t', cliente: s.cliente);
    await tester.pumpWidget(MaterialApp(home: TelaLiga(api: api, ligaId: 9)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('botao-campeonato')), findsNothing);

    await tester.tap(find.byKey(const Key('botao-iniciar-liga')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('switch-modo-teste')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('campo-intervalo')), '0');
    await tester.tap(find.byKey(const Key('botao-confirmar-inicio')));
    await tester.pumpAndSettle();
    expect(find.text('Informe de 1 a 1440'), findsOneWidget);
    expect(s.corpoInicio, isNull);

    await tester.enterText(find.byKey(const Key('campo-intervalo')), '3');
    await tester.tap(find.byKey(const Key('botao-confirmar-inicio')));
    await tester.pumpAndSettle();

    expect(s.corpoInicio, {'intervaloMinutos': 3});
    expect(find.byKey(const Key('botao-iniciar-liga')), findsNothing);
    expect(find.byKey(const Key('botao-campeonato')), findsOneWidget);
    expect(find.byKey(const Key('codigo-convite')), findsNothing);
  });

  testWidgets('sem modo de teste não envia intervalo', (tester) async {
    final s = LigaFalsa();
    final api = ClienteApi('http://t', cliente: s.cliente);
    await tester.pumpWidget(MaterialApp(home: TelaLiga(api: api, ligaId: 9)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('botao-iniciar-liga')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('botao-confirmar-inicio')));
    await tester.pumpAndSettle();
    expect(s.corpoInicio, isEmpty);
  });

  testWidgets('mostra classificação, jogos e o detalhe da partida', (
    tester,
  ) async {
    final s = LigaFalsa()..estado = 'em_andamento';
    final api = ClienteApi('http://t', cliente: s.cliente);
    await tester.pumpWidget(
      MaterialApp(home: TelaCampeonato(api: api, ligaId: 9, meuClubeId: 1)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tabela-classificacao')), findsOneWidget);
    expect(find.text('Vale Verde'), findsOneWidget);
    expect(find.text('-1'), findsOneWidget);

    await tester.tap(find.text('Jogos'));
    await tester.pumpAndSettle();
    expect(find.text('Rodada 1 · Dom 20/12 21:00'), findsOneWidget);
    expect(find.text('Vale Verde 2 x 1 Porto Alto'), findsOneWidget);
    expect(find.text('Porto Alto x Vale Verde'), findsOneWidget);

    await tester.tap(find.byKey(const Key('partida-10')));
    await tester.pumpAndSettle();
    expect(find.text('2 x 1'), findsOneWidget);
    expect(find.text('Gol Joca Andrade (Vale Verde) · 1 x 0'), findsOneWidget);
    expect(find.text('55'), findsOneWidget);
    expect(find.text('Finalizações'), findsOneWidget);
  });

  test('converte horário UTC para Brasília', () {
    expect(dataHoraBrasilia('2026-12-24T00:00:00Z'), 'Qua 23/12 21:00');
  });

  testWidgets('aviso de quando a IA comandou o clube some ao tocar Entendi', (
    tester,
  ) async {
    final s = LigaFalsa()
      ..estado = 'em_andamento'
      ..aviso =
          'Enquanto você esteve fora, a IA comandou seu clube em 4 '
          'partidas: 2 vitórias, 1 empate e 1 derrota. O comando voltou '
          'para você.';
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: TelaLiga(
          api: ClienteApi('http://t', cliente: s.cliente),
          ligaId: 9,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Temporada 2'), findsOneWidget);
    expect(find.byKey(const Key('aviso-ia')), findsOneWidget);
    expect(find.textContaining('a IA comandou seu clube em 4'), findsOneWidget);
    expect(find.text('Gestor: Ana · ausente, IA no comando'), findsOneWidget);
    await tester.tap(find.byKey(const Key('botao-entendi')));
    await tester.pumpAndSettle();
    expect(s.pedidos, contains('DELETE /ligas/9/aviso'));
    expect(find.byKey(const Key('aviso-ia')), findsNothing);
  });

  testWidgets('histórico mostra o campeão e a tabela final da temporada', (
    tester,
  ) async {
    final s = LigaFalsa()..estado = 'em_andamento';
    await tester.pumpWidget(
      MaterialApp(
        home: TelaCampeonato(
          api: ClienteApi('http://t', cliente: s.cliente),
          ligaId: 9,
          meuClubeId: 1,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Temporadas'));
    await tester.pumpAndSettle();
    expect(find.text('Campeão: Porto Alto (13 pontos)'), findsOneWidget);
    expect(find.text('Em andamento'), findsOneWidget);
    await tester.tap(find.byKey(const Key('temporada-1')));
    await tester.pumpAndSettle();
    expect(find.text('Temporada 1'), findsWidgets);
    expect(find.text('13'), findsOneWidget);
    expect(
      s.pedidos.where((p) => p == 'GET /ligas/9/classificacao'),
      isNotEmpty,
    );
  });
}

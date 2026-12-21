import 'dart:convert';

import 'package:app_futebol/src/cliente_api.dart';
import 'package:app_futebol/src/config.dart';
import 'package:app_futebol/src/telas/tela_liga.dart';
import 'package:app_futebol/src/telas/tela_login.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

http.Response _json(Object o, [int s = 200]) => http.Response(
  jsonEncode(o),
  s,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  group('endereço do servidor', () {
    test('no navegador, o app compilado usa o endereço da própria página', () {
      final pagina = Uri.parse('http://192.168.0.10:8080/#/convite/ABC234');
      expect(
        enderecoApi(pagina: pagina, release: true),
        'http://192.168.0.10:8080',
      );
      // Em desenvolvimento (flutter run), a API fica na porta 8080.
      expect(
        enderecoApi(
          pagina: Uri.parse('http://localhost:5000/'),
          release: false,
        ),
        'http://localhost:8080',
      );
    });

    test('o que a pessoa digita vira um endereço completo', () {
      expect(
        normalizarEnderecoServidor('192.168.0.10'),
        'http://192.168.0.10:8080',
      );
      expect(
        normalizarEnderecoServidor(' http://192.168.0.10:9000/ '),
        'http://192.168.0.10:9000',
      );
      expect(
        normalizarEnderecoServidor('https://jogo.exemplo.com'),
        'https://jogo.exemplo.com',
      );
      expect(normalizarEnderecoServidor(''), isNull);
      expect(normalizarEnderecoServidor('ftp://x'), isNull);
    });

    test('link de convite aponta para onde o app está aberto', () {
      expect(
        linkConvite('ABC234', pagina: Uri.parse('http://192.168.0.10:8080/')),
        'http://192.168.0.10:8080/#/convite/ABC234',
      );
    });
  });

  testWidgets('login: troca o servidor só se ele responder', (tester) async {
    final api = ClienteApi(
      'http://10.0.2.2:8080',
      cliente: MockClient((req) async {
        if (req.url.host == '192.168.0.10' && req.url.path == '/saude') {
          return _json({'status': 'ok', 'banco': 'ok', 'versaoMotor': '0.1.0'});
        }
        throw Exception('sem rede');
      }),
    );
    String? gravado;
    await tester.pumpWidget(
      MaterialApp(
        home: TelaLogin(
          api: api,
          aoEntrar: (_) {},
          aoTrocarServidor: (e) async {
            gravado = e;
            api.endereco = e;
          },
        ),
      ),
    );
    expect(find.text('Servidor: http://10.0.2.2:8080'), findsOneWidget);

    await tester.tap(find.byKey(const Key('botao-servidor')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('campo-servidor')),
      '192.168.0.99',
    );
    await tester.tap(find.byKey(const Key('botao-salvar-servidor')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Não foi possível falar com o servidor'),
      findsOneWidget,
    );
    expect(gravado, isNull);
    expect(api.endereco, 'http://10.0.2.2:8080');

    await tester.enterText(
      find.byKey(const Key('campo-servidor')),
      '192.168.0.10',
    );
    await tester.tap(find.byKey(const Key('botao-salvar-servidor')));
    await tester.pumpAndSettle();
    expect(gravado, 'http://192.168.0.10:8080');
    expect(
      find.descendant(
        of: find.byKey(const Key('botao-servidor')),
        matching: find.text('Servidor: http://192.168.0.10:8080'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('sem a opção (navegador), o login não mostra o servidor', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: TelaLogin(api: ClienteApi('http://t'), aoEntrar: (_) {}),
      ),
    );
    expect(find.byKey(const Key('botao-servidor')), findsNothing);
  });

  testWidgets(
    'liga em andamento: convida para clube deixado e o gestor pode sair',
    (tester) async {
      // Tela alta, para a lista da liga caber inteira.
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final pedidos = <String>[];
      final api = ClienteApi(
        'http://t',
        cliente: MockClient((req) async {
          pedidos.add('${req.method} ${req.url.path}');
          switch ('${req.method} ${req.url.path}') {
            case 'GET /ligas/9':
              return _json({
                'id': 9,
                'nome': 'Liga dos Amigos',
                'estado': 'em_andamento',
                'organizador': 'Ana',
                'souOrganizador': false,
                'codigoConvite': 'ABC234',
                'linkConvite': 'http://app/#/convite/ABC234',
                'configuracao': {
                  'quantidadeClubes': 3,
                  'completarComIa': true,
                  'saldoInicial': 20000000,
                  'diasDaSemana': [3, 7],
                  'horario': '21:00',
                },
                'temporadaAtual': 1,
                'meuClubeId': 1,
                'clubes': [
                  {
                    'id': 1,
                    'nome': 'Vale Verde',
                    'nivel': 70.0,
                    'controlador': 'humano',
                    'gestor': 'Telmo',
                    'livre': false,
                  },
                  {
                    'id': 2,
                    'nome': 'Porto Alto',
                    'nivel': 66.0,
                    'controlador': 'ia',
                    'gestor': null,
                    'livre': true,
                  },
                  {
                    'id': 3,
                    'nome': 'Serra Azul',
                    'nivel': 60.0,
                    'controlador': 'ia',
                    'gestor': null,
                    'livre': false,
                  },
                ],
              });
            case 'POST /ligas/9/sair':
              return _json({'ligaId': 9, 'clubeId': 1});
          }
          return _json({'erro': 'rota inesperada'}, 500);
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => TelaLiga(api: api, ligaId: 9),
                  ),
                ),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('cartao-convite')), findsOneWidget);
      expect(find.textContaining('Há 1 clube sem gestor'), findsOneWidget);
      expect(find.text('ABC234'), findsOneWidget);

      await tester.tap(find.byKey(const Key('botao-deixar-clube')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('A IA passa a comandar o clube'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('botao-confirmar-saida')));
      await tester.pumpAndSettle();

      expect(pedidos, contains('POST /ligas/9/sair'));
      // Quem não organiza a liga volta para a lista.
      expect(find.text('abrir'), findsOneWidget);
    },
  );
}

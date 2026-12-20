import 'dart:convert';

import 'package:app_futebol/main.dart';
import 'package:app_futebol/src/cliente_api.dart';
import 'package:app_futebol/src/formato.dart';
import 'package:app_futebol/src/sessao.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Servidor falso em memória, só com o necessário para os testes.
class ServidorFalso {
  final pedidos = <String>[];
  final ligas = <Map<String, dynamic>>[];
  final clubes = [
    {
      'id': 1,
      'nome': 'Esporte Clube Vale Verde',
      'nivel': 70.2,
      'controlador': 'ia',
      'gestor': null,
      'livre': true,
    },
    {
      'id': 2,
      'nome': 'Atlético Porto Alto',
      'nivel': 66.0,
      'controlador': 'humano',
      'gestor': 'Ana',
      'livre': false,
    },
  ];

  late final cliente = MockClient((req) async {
    pedidos.add('${req.method} ${req.url.path}');
    final logado = req.headers['authorization'] == 'Bearer tok';
    http.Response json(Object o, [int s = 200]) => http.Response(
      jsonEncode(o),
      s,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
    switch ('${req.method} ${req.url.path}') {
      case 'POST /contas':
      case 'POST /sessoes':
        return json({
          'token': 'tok',
          'usuario': {'id': 1, 'nome': 'Telmo'},
        });
      case 'GET /eu':
        return logado ? json({'id': 1}) : json({'erro': 'Faça login'}, 401);
      case 'GET /ligas':
        return json(ligas);
      case 'GET /convites/ABC234':
        return json({
          'id': 9,
          'nome': 'Liga dos Amigos',
          'organizador': 'Ana',
          'clubes': clubes,
        });
      case 'GET /convites/XXXXXX':
        return json({'erro': 'Código de convite não encontrado'}, 404);
      case 'POST /convites/ABC234/entrar':
        return json({'ligaId': 9, 'clubeId': 1});
      case 'GET /ligas/9':
        return json({
          'id': 9,
          'nome': 'Liga dos Amigos',
          'estado': 'aguardando',
          'organizador': 'Ana',
          'souOrganizador': false,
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
          'clubes': clubes,
        });
    }
    return json({'erro': 'rota inesperada no teste'}, 500);
  });
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('sem sessão mostra login; cadastro leva a Minhas ligas', (
    tester,
  ) async {
    final s = ServidorFalso();
    await tester.pumpWidget(
      AppFutebol(api: ClienteApi('http://t', cliente: s.cliente)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Gestor de Futebol'), findsOneWidget);

    await tester.tap(find.text('Não tem conta? Cadastre-se'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('campo-nome')), 'Telmo');
    await tester.enterText(find.byKey(const Key('campo-email')), 't@x.com');
    await tester.enterText(find.byKey(const Key('campo-senha')), '12345678');
    await tester.tap(find.byKey(const Key('botao-enviar')));
    await tester.pumpAndSettle();

    expect(find.text('Minhas ligas'), findsOneWidget);
    expect(find.textContaining('ainda não participa'), findsOneWidget);
    expect(await ArmazemSessao().ler(), 'tok');
  });

  testWidgets('senha curta não é enviada', (tester) async {
    final s = ServidorFalso();
    await tester.pumpWidget(
      AppFutebol(api: ClienteApi('http://t', cliente: s.cliente)),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('campo-email')), 't@x.com');
    await tester.enterText(find.byKey(const Key('campo-senha')), '123');
    await tester.tap(find.byKey(const Key('botao-enviar')));
    await tester.pumpAndSettle();
    expect(find.text('Mínimo de 8 caracteres'), findsOneWidget);
    expect(s.pedidos, isNot(contains('POST /sessoes')));
  });

  testWidgets('sessão salva abre direto em Minhas ligas', (tester) async {
    SharedPreferences.setMockInitialValues({'token_sessao': 'tok'});
    final s = ServidorFalso();
    await tester.pumpWidget(
      AppFutebol(api: ClienteApi('http://t', cliente: s.cliente)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Minhas ligas'), findsOneWidget);
  });

  testWidgets('entra por convite escolhendo um clube livre', (tester) async {
    SharedPreferences.setMockInitialValues({'token_sessao': 'tok'});
    final s = ServidorFalso();
    await tester.pumpWidget(
      AppFutebol(api: ClienteApi('http://t', cliente: s.cliente)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('botao-entrar-convite')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('campo-codigo')), 'abc234');
    await tester.tap(find.byKey(const Key('botao-buscar-convite')));
    await tester.pumpAndSettle();
    expect(find.text('Liga dos Amigos'), findsOneWidget);
    expect(find.text('Gestor: Ana'), findsOneWidget);

    await tester.tap(find.text('Esporte Clube Vale Verde'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Assumir'));
    await tester.pumpAndSettle();

    expect(s.pedidos, contains('POST /convites/ABC234/entrar'));
    expect(find.byKey(const Key('codigo-convite')), findsOneWidget);
  });

  testWidgets('código inexistente mostra o erro do servidor', (tester) async {
    SharedPreferences.setMockInitialValues({'token_sessao': 'tok'});
    final s = ServidorFalso();
    await tester.pumpWidget(
      AppFutebol(api: ClienteApi('http://t', cliente: s.cliente)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('botao-entrar-convite')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('campo-codigo')), 'XXXXXX');
    await tester.tap(find.byKey(const Key('botao-buscar-convite')));
    await tester.pumpAndSettle();
    expect(find.text('Código de convite não encontrado'), findsOneWidget);
  });

  testWidgets('link de convite abre a tela de convite após o login', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'token_sessao': 'tok'});
    final s = ServidorFalso();
    await tester.pumpWidget(
      AppFutebol(
        api: ClienteApi('http://t', cliente: s.cliente),
        codigoConvite: 'ABC234',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Entrar por convite'), findsWidgets);
    expect(find.text('Liga dos Amigos'), findsOneWidget);
  });

  test('extrai o código do link de convite', () {
    expect(
      codigoConviteDaUrl(Uri.parse('http://app/#/convite/abc234')),
      'ABC234',
    );
    expect(codigoConviteDaUrl(Uri.parse('http://app/')), isNull);
  });

  test('formata reais', () {
    expect(reais(20000000), r'R$ 20.000.000');
    expect(reais(999), r'R$ 999');
    expect(reais(-1500), r'-R$ 1.500');
  });
}

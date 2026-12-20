import 'dart:convert';

import 'package:app_futebol/main.dart';
import 'package:app_futebol/src/cliente_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('mostra sucesso quando o servidor responde ok', (tester) async {
    final cliente = MockClient((req) async {
      expect(req.url.path, '/saude');
      return http.Response(
        jsonEncode({'status': 'ok', 'banco': 'ok', 'versaoMotor': '0.1.0'}),
        200,
      );
    });
    await tester.pumpWidget(
      AppFutebol(api: ClienteApi('http://teste', cliente: cliente)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Servidor e banco funcionando'), findsOneWidget);
    expect(find.text('Motor no servidor: 0.1.0'), findsOneWidget);
  });

  testWidgets('mostra erro quando o servidor está fora do ar', (tester) async {
    final cliente = MockClient((_) async => throw Exception('sem rede'));
    await tester.pumpWidget(
      AppFutebol(api: ClienteApi('http://teste', cliente: cliente)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Não foi possível falar com o servidor'), findsOneWidget);
  });
}

import 'dart:convert';

import 'package:postgres/postgres.dart';
import 'package:servidor/servidor.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

import 'apoio.dart';

void main() {
  late Pool<void> banco;
  setUp(() async => banco = await bancoDeTesteLimpo());
  tearDown(() => banco.close());

  test('GET /saude responde ok com o banco ligado', () async {
    final api = criarApi(banco);
    final resp = await api(Request('GET', Uri.parse('http://localhost/saude')));
    expect(resp.statusCode, 200);
    final corpo = jsonDecode(await resp.readAsString()) as Map;
    expect(corpo['status'], 'ok');
    expect(corpo['banco'], 'ok');
    expect(corpo['versaoMotor'], isNotEmpty);
    expect(resp.headers['access-control-allow-origin'], '*');
  });

  test('rota inexistente responde 404', () async {
    final api = criarApi(banco);
    final resp =
        await api(Request('GET', Uri.parse('http://localhost/nao-existe')));
    expect(resp.statusCode, 404);
  });
}

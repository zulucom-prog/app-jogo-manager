import 'dart:convert';
import 'dart:io';

import 'package:postgres/postgres.dart';
import 'package:servidor/servidor.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

/// Abre o banco de TESTE (nunca o banco principal), apaga tudo e aplica
/// as migrações do zero. Por padrão usa o banco `futebol_teste`.
Future<Pool<void>> bancoDeTesteLimpo() async {
  final env = Map<String, String>.from(Platform.environment);
  env['DB_NAME'] = env['DB_TEST_NAME'] ?? 'futebol_teste';
  final config = Config.doAmbiente(env);
  final banco = abrirBanco(config, maxConexoes: 10);
  await aguardarBanco(banco, limite: const Duration(seconds: 10));
  await banco.execute('DROP SCHEMA public CASCADE');
  await banco.execute('CREATE SCHEMA public');
  await aplicarMigracoes(banco, 'migrations');
  return banco;
}

/// Cliente de teste que chama a API sem abrir porta de rede.
class ClienteTeste {
  ClienteTeste(this.api);
  final Handler api;
  String? token;

  Future<(int, dynamic)> chamar(String metodo, String caminho,
      [Map<String, dynamic>? corpo]) async {
    final resp = await api(Request(
      metodo,
      Uri.parse('http://localhost$caminho'),
      body: corpo == null ? null : jsonEncode(corpo),
      headers: {if (token != null) 'authorization': 'Bearer $token'},
    ));
    final texto = await resp.readAsString();
    return (resp.statusCode, texto.isEmpty ? null : jsonDecode(texto));
  }

  Future<void> cadastrar(String nome, String email) async {
    final (st, corpo) = await chamar('POST', '/contas',
        {'nome': nome, 'email': email, 'senha': 'senha-segura'});
    expect(st, 201, reason: '$corpo');
    token = corpo['token'] as String;
  }
}

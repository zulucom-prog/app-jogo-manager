import 'dart:io';

import 'package:postgres/postgres.dart';
import 'package:servidor/servidor.dart';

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

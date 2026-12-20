import 'package:postgres/postgres.dart';

import 'config.dart';

/// Abre um conjunto de conexões com o PostgreSQL.
Pool<void> abrirBanco(Config c, {int maxConexoes = 5}) {
  return Pool.withEndpoints(
    [
      Endpoint(
        host: c.dbHost,
        port: c.dbPorta,
        database: c.dbNome,
        username: c.dbUsuario,
        password: c.dbSenha,
      ),
    ],
    settings: PoolSettings(
      maxConnectionCount: maxConexoes,
      sslMode: SslMode.disable,
    ),
  );
}

/// Espera o banco aceitar conexões (útil quando tudo sobe junto no Docker).
Future<void> aguardarBanco(Pool<void> banco,
    {Duration limite = const Duration(seconds: 60)}) async {
  final fim = DateTime.now().add(limite);
  while (true) {
    try {
      await banco.execute('SELECT 1');
      return;
    } catch (e) {
      if (DateTime.now().isAfter(fim)) rethrow;
      await Future<void>.delayed(const Duration(seconds: 2));
    }
  }
}

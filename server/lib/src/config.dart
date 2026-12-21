import 'dart:io';

/// Configuração lida de variáveis de ambiente, com valores padrão
/// que funcionam no Docker Compose e no desenvolvimento local.
class Config {
  Config({
    required this.dbHost,
    required this.dbPorta,
    required this.dbNome,
    required this.dbUsuario,
    required this.dbSenha,
    required this.portaApi,
    required this.pastaMigracoes,
    required this.urlApp,
    required this.pastaWeb,
  });

  factory Config.doAmbiente([Map<String, String>? env]) {
    final e = env ?? Platform.environment;
    return Config(
      dbHost: e['DB_HOST'] ?? 'localhost',
      dbPorta: int.parse(e['DB_PORT'] ?? '5432'),
      dbNome: e['DB_NAME'] ?? 'futebol',
      dbUsuario: e['DB_USER'] ?? 'futebol',
      dbSenha: e['DB_PASSWORD'] ?? 'futebol',
      portaApi: int.parse(e['PORT'] ?? '8080'),
      pastaMigracoes: e['MIGRATIONS_DIR'] ?? 'migrations',
      urlApp: e['APP_URL'] ?? 'http://localhost:5000',
      pastaWeb: e['WEB_DIR'] ?? '../app/build/web',
    );
  }

  final String dbHost;
  final int dbPorta;
  final String dbNome;
  final String dbUsuario;
  final String dbSenha;
  final int portaApi;
  final String pastaMigracoes;

  /// Endereço do app, usado nos links de convite.
  final String urlApp;

  /// Pasta do app compilado para navegador (`flutter build web`), servido
  /// na mesma porta da API. Se não existir, só a API responde.
  final String pastaWeb;
}

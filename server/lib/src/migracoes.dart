import 'dart:io';

import 'package:postgres/postgres.dart';

/// Aplica, em ordem alfabética, os arquivos `.sql` da pasta de migrações
/// que ainda não foram aplicados. Cada arquivo roda numa transação.
///
/// Retorna a lista de arquivos aplicados nesta execução.
Future<List<String>> aplicarMigracoes(Pool<void> banco, String pasta) async {
  await banco.execute('''
    CREATE TABLE IF NOT EXISTS migracao_aplicada (
      nome TEXT PRIMARY KEY,
      aplicada_em TIMESTAMPTZ NOT NULL DEFAULT now()
    )
  ''');

  final arquivos = Directory(pasta)
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.sql'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  final aplicadas = <String>[];
  for (final arquivo in arquivos) {
    final nome = arquivo.uri.pathSegments.last;
    final jaAplicada = await banco.execute(
      Sql.named('SELECT 1 FROM migracao_aplicada WHERE nome = @nome'),
      parameters: {'nome': nome},
    );
    if (jaAplicada.isNotEmpty) continue;

    final sql = await arquivo.readAsString();
    await banco.runTx((tx) async {
      for (final comando in _separarComandos(sql)) {
        await tx.execute(comando);
      }
      await tx.execute(
        Sql.named('INSERT INTO migracao_aplicada (nome) VALUES (@nome)'),
        parameters: {'nome': nome},
      );
    });
    aplicadas.add(nome);
  }
  return aplicadas;
}

/// Separa um arquivo SQL em comandos por ponto e vírgula no fim da linha.
/// Simples de propósito: as migrações não usam funções com `;` internos.
List<String> _separarComandos(String sql) {
  final semComentarios =
      sql.split('\n').where((l) => !l.trimLeft().startsWith('--')).join('\n');
  return semComentarios
      .split(RegExp(r';\s*(\n|$)'))
      .map((c) => c.trim())
      .where((c) => c.isNotEmpty)
      .toList();
}

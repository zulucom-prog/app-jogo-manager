import 'dart:io';

import 'package:postgres/postgres.dart';

/// Aplica, em ordem alfabética, os arquivos `.sql` da pasta de migrações
/// que ainda não foram aplicados. Cada arquivo roda numa transação.
///
/// A API e o worker sobem ao mesmo tempo e os dois chamam esta função; uma
/// trava do Postgres (advisory lock) garante que só um aplica cada arquivo.
///
/// Retorna a lista de arquivos aplicados nesta execução.
Future<List<String>> aplicarMigracoes(Pool<void> banco, String pasta) async {
  await banco.runTx((tx) async {
    await tx.execute(_travar);
    await tx.execute('''
      CREATE TABLE IF NOT EXISTS migracao_aplicada (
        nome TEXT PRIMARY KEY,
        aplicada_em TIMESTAMPTZ NOT NULL DEFAULT now()
      )
    ''');
  });

  final arquivos = Directory(pasta)
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.sql'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  final aplicadas = <String>[];
  for (final arquivo in arquivos) {
    final nome = arquivo.uri.pathSegments.last;
    final sql = await arquivo.readAsString();
    final aplicou = await banco.runTx((tx) async {
      await tx.execute(_travar);
      final jaAplicada = await tx.execute(
        Sql.named('SELECT 1 FROM migracao_aplicada WHERE nome = @nome'),
        parameters: {'nome': nome},
      );
      if (jaAplicada.isNotEmpty) return false;
      for (final comando in _separarComandos(sql)) {
        await tx.execute(comando);
      }
      await tx.execute(
        Sql.named('INSERT INTO migracao_aplicada (nome) VALUES (@nome)'),
        parameters: {'nome': nome},
      );
      return true;
    });
    if (aplicou) aplicadas.add(nome);
  }
  return aplicadas;
}

/// Trava liberada sozinha no fim da transação. O número só identifica
/// "migrações deste app".
const _travar = 'SELECT pg_advisory_xact_lock(7270001)';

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

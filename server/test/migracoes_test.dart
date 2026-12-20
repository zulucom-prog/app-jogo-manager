import 'package:postgres/postgres.dart';
import 'package:servidor/servidor.dart';
import 'package:test/test.dart';

import 'apoio.dart';

void main() {
  late Pool<void> banco;
  setUp(() async => banco = await bancoDeTesteLimpo());
  tearDown(() => banco.close());

  test('migrações sobem do zero e criam a tabela de tarefas', () async {
    final r = await banco.execute("SELECT to_regclass('public.tarefa')");
    expect(r.first[0], isNotNull);
  });

  test('aplicar de novo não faz nada (idempotente)', () async {
    final segunda = await aplicarMigracoes(banco, 'migrations');
    expect(segunda, isEmpty);
  });

  test('API e worker subindo juntos não brigam pelas migrações', () async {
    await banco.execute('DROP SCHEMA public CASCADE');
    await banco.execute('CREATE SCHEMA public');
    final resultados = await Future.wait([
      for (var i = 0; i < 3; i++) aplicarMigracoes(banco, 'migrations'),
    ]);
    final todas = resultados.expand((r) => r).toList();
    expect(todas.length, todas.toSet().length, reason: 'nada aplicado 2x');
    final r = await banco.execute('SELECT count(*) FROM migracao_aplicada');
    expect(r.first[0], todas.length);
  });
}

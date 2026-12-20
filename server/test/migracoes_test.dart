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
}

import 'package:postgres/postgres.dart';
import 'package:servidor/servidor.dart';
import 'package:test/test.dart';

import 'apoio.dart';

void main() {
  late Pool<void> banco;
  late Fila fila;
  setUp(() async {
    banco = await bancoDeTesteLimpo();
    fila = Fila(banco);
  });
  tearDown(() => banco.close());

  test('tarefa futura não é reservada antes da hora', () async {
    await fila.enfileirar('ping', {},
        executarEm: DateTime.now().add(const Duration(hours: 1)));
    expect(await fila.reservar('w1'), isNull);
  });

  test('tarefa vencida é reservada com seus dados', () async {
    final id = await fila.enfileirar('ping', {'partida': 7});
    final t = await fila.reservar('w1');
    expect(t, isNotNull);
    expect(t!.id, id);
    expect(t.dados['partida'], 7);
    expect(t.tentativas, 1);
  });

  test('cada tarefa roda uma vez só, mesmo com vários workers', () async {
    const total = 50;
    for (var i = 0; i < total; i++) {
      await fila.enfileirar('ping', {'n': i});
    }
    final executadas = <int>[];
    final workers = List.generate(
      5,
      (w) => Worker(Fila(banco), 'w$w', executores: {
        'ping': (t) async => executadas.add(t.dados['n'] as int),
      }),
    );
    // Os cinco workers disputam a fila ao mesmo tempo até ela esvaziar.
    await Future.wait(workers.map((w) async {
      while (await w.executarUma()) {}
    }));
    expect(executadas.length, total);
    expect(executadas.toSet().length, total, reason: 'nenhuma repetida');
    final r = await banco
        .execute("SELECT count(*) FROM tarefa WHERE estado = 'concluida'");
    expect(r.first[0], total);
  });

  test('erro no executor marca a tarefa como falha', () async {
    final id = await fila.enfileirar('quebra', {});
    final w = Worker(fila, 'w1', executores: {
      'quebra': (_) async => throw StateError('falhou de propósito'),
    });
    await w.executarUma();
    final r = await banco.execute(
        Sql.named('SELECT estado, erro FROM tarefa WHERE id = @id'),
        parameters: {'id': id});
    expect(r.first[0], 'falhou');
    expect(r.first[1], contains('falhou de propósito'));
  });

  test('tipo desconhecido vira falha em vez de travar o worker', () async {
    await fila.enfileirar('inexistente', {});
    await Worker(fila, 'w1').executarUma();
    final r = await banco.execute('SELECT estado FROM tarefa');
    expect(r.first[0], 'falhou');
  });
}

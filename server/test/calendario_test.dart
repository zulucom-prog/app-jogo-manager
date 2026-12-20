import 'package:servidor/servidor.dart';
import 'package:test/test.dart';

void main() {
  group('turno e returno', () {
    for (final n in [2, 3, 4, 7, 10, 20]) {
      test('$n clubes: todos se enfrentam em casa e fora, uma vez por rodada',
          () {
        final clubes = List.generate(n, (i) => i + 1);
        final jogos = turnoEReturno(clubes);
        expect(jogos, hasLength(n * (n - 1)));
        final pares = jogos.map((j) => '${j.mandante}-${j.visitante}').toSet();
        expect(pares, hasLength(n * (n - 1)), reason: 'nenhum jogo repetido');
        final rodadas = jogos.map((j) => j.rodada).toSet();
        expect(rodadas.length, n.isEven ? 2 * (n - 1) : 2 * n);
        for (final r in rodadas) {
          final daRodada = jogos.where((j) => j.rodada == r);
          final times = daRodada.expand((j) => [j.mandante, j.visitante]);
          expect(times.toSet().length, times.length,
              reason: 'ninguém joga duas vezes na rodada $r');
        }
        for (final c in clubes) {
          expect(jogos.where((j) => j.mandante == c), hasLength(n - 1),
              reason: 'clube $c joga n-1 vezes em casa');
        }
      });
    }

    test('recusa menos de 2 clubes', () {
      expect(() => turnoEReturno([1]), throwsArgumentError);
    });
  });

  group('datas das rodadas', () {
    test('quarta e domingo às 21h de Brasília viram 00h UTC do dia seguinte',
        () {
      // Segunda-feira, 21/12/2026, 12h UTC.
      final datas = datasDasRodadas(
        quantidade: 4,
        depoisDe: DateTime.utc(2026, 12, 21, 12),
        diasDaSemana: [3, 7],
        horario: '21:00',
      );
      expect(datas, [
        DateTime.utc(2026, 12, 24, 0), // quarta 23/12 21h BRT
        DateTime.utc(2026, 12, 28, 0), // domingo 27/12 21h BRT
        DateTime.utc(2026, 12, 31, 0), // quarta 30/12
        DateTime.utc(2027, 1, 4, 0), // domingo 03/01
      ]);
    });

    test('não agenda no passado do mesmo dia', () {
      // Quarta 23/12/2026, 22h em Brasília (01h UTC de 24/12).
      final datas = datasDasRodadas(
        quantidade: 1,
        depoisDe: DateTime.utc(2026, 12, 24, 1),
        diasDaSemana: [3],
        horario: '21:00',
      );
      expect(datas.single, DateTime.utc(2026, 12, 31, 0));
    });
  });
}

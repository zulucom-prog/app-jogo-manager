import 'package:engine/engine.dart';
import 'package:test/test.dart';

/// Valores gerados pela semente 12345, conferidos na VM e em JavaScript.
const referencia = <int>[979728, 484205, 509428];

void main() {
  group('Aleatorio', () {
    test('mesma semente gera a mesma sequência', () {
      final a = Aleatorio(42);
      final b = Aleatorio(42);
      for (var i = 0; i < 1000; i++) {
        expect(a.proximoDouble(), b.proximoDouble());
      }
    });

    test('sementes diferentes geram sequências diferentes', () {
      final a = List.generate(10, (_) => Aleatorio(1).proximoDouble());
      final b = List.generate(10, (_) => Aleatorio(2).proximoDouble());
      expect(a, isNot(equals(b)));
    });

    test('valores ficam em [0, 1) e têm média próxima de 0,5', () {
      final r = Aleatorio(7);
      var soma = 0.0;
      const n = 100000;
      for (var i = 0; i < n; i++) {
        final v = r.proximoDouble();
        expect(v, greaterThanOrEqualTo(0));
        expect(v, lessThan(1));
        soma += v;
      }
      expect(soma / n, closeTo(0.5, 0.01));
    });

    test('derivado é estável e independente por minuto', () {
      final m10 = Aleatorio.derivado(99, 10, 0).proximoDouble();
      final m10b = Aleatorio.derivado(99, 10, 0).proximoDouble();
      final m11 = Aleatorio.derivado(99, 11, 0).proximoDouble();
      expect(m10, m10b);
      expect(m10, isNot(m11));
    });

    test('sequência de referência é estável (igual em VM e web)', () {
      // Se este teste quebrar, partidas antigas deixam de ser reproduzíveis.
      final r = Aleatorio(12345);
      expect(List.generate(3, (_) => r.proximoInt(1000000)), referencia);
    });

    test('proximoInt respeita o limite', () {
      final r = Aleatorio(3);
      for (var i = 0; i < 1000; i++) {
        expect(r.proximoInt(6), inInclusiveRange(0, 5));
      }
      expect(() => r.proximoInt(0), throwsArgumentError);
    });
  });
}

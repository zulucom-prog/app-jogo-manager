import 'package:engine/engine.dart';
import 'package:test/test.dart';

void main() {
  test('mesma semente gera o mesmo clube', () {
    final a = Gerador(5).clube(70);
    final b = Gerador(5).clube(70);
    expect(a.nome, b.nome);
    expect(a.elenco.map((x) => x.toJson()).toList(),
        b.elenco.map((x) => x.toJson()).toList());
  });

  test('elenco tem 22 atletas na composição padrão, com ids únicos', () {
    final c = Gerador(9).clube(65);
    expect(c.elenco, hasLength(22));
    for (final e in Gerador.composicaoElenco.entries) {
      expect(c.elenco.where((a) => a.posicao == e.key), hasLength(e.value));
    }
    expect(c.elenco.map((a) => a.id).toSet(), hasLength(22));
  });

  test('atributos ficam entre 1 e 99', () {
    for (final a in Gerador(3).clube(95).elenco + Gerador(4).clube(5).elenco) {
      for (final v in a.atributos.toJson().values) {
        expect(v, inInclusiveRange(1, 99));
      }
    }
  });

  test('clube de nível maior tem atletas melhores', () {
    double media(Clube c) =>
        c.elenco.map((a) => a.geral).reduce((x, y) => x + y) / c.elenco.length;
    final g = Gerador(11);
    expect(media(g.clube(80)), greaterThan(media(g.clube(55)) + 15));
  });

  test('liga não repete nomes de clubes', () {
    final liga = Gerador(2).liga(20);
    expect(liga.map((c) => c.nome).toSet(), hasLength(20));
    expect(liga.map((c) => c.id).toSet(), hasLength(20));
  });
}

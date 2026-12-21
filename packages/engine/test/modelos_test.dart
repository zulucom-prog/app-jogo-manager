import 'package:engine/engine.dart';
import 'package:test/test.dart';

void main() {
  final g = Gerador(1);

  test('atleta rende mais na posição principal', () {
    final ata = g.atleta(Posicao.atacante, 70);
    expect(ata.adequacao(Posicao.atacante), 1.0);
    expect(ata.adequacao(Posicao.zagueiro), lessThan(1.0));
    expect(ata.adequacao(Posicao.goleiro), lessThan(0.5));
    expect(ata.notaNaPosicao(Posicao.atacante),
        greaterThan(ata.notaNaPosicao(Posicao.zagueiro)));
  });

  test('goleiro é bom no gol e ruim na linha', () {
    final gol = g.atleta(Posicao.goleiro, 70);
    expect(gol.notaNaPosicao(Posicao.goleiro),
        greaterThan(gol.notaNaPosicao(Posicao.atacante)));
  });

  test('tática recusa escalação inválida', () {
    final ids = List.generate(11, (i) => 'a$i');
    expect(() => Tatica(formacao: Formacao.f442, titulares: ids.sublist(1)),
        throwsArgumentError);
    expect(
        () => Tatica(
            formacao: Formacao.f442, titulares: [...ids.sublist(1), 'a1']),
        throwsArgumentError);
    expect(() => Tatica(formacao: Formacao.f442, titulares: ids, pressao: 1.5),
        throwsArgumentError);
  });

  test('toda formação tem 11 vagas e 1 goleiro na primeira', () {
    for (final f in Formacao.values) {
      expect(f.posicoes, hasLength(11), reason: f.nome);
      expect(f.posicoes.first, Posicao.goleiro, reason: f.nome);
      expect(f.vagas(Setor.goleiro), 1, reason: f.nome);
    }
  });

  test('atleta e tática sobrevivem à conversão para JSON', () {
    final a = g.atleta(Posicao.meia, 65);
    final b = Atleta.fromJson(a.toJson());
    expect(b.toJson(), a.toJson());
    final t = Tatica(
        formacao: Formacao.f433,
        titulares: List.generate(11, (i) => 'x$i'),
        estilo: Estilo.ofensivo,
        pressao: 0.8);
    expect(Tatica.fromJson(t.toJson()).toJson(), t.toJson());
  });

  test('clube vai e volta em JSON com o elenco inteiro', () {
    final c = Gerador(3).clube(65);
    final d = Clube.fromJson(c.toJson());
    expect(d.nome, c.nome);
    expect([for (final a in d.elenco) a.toJson()],
        [for (final a in c.elenco) a.toJson()]);
  });
}

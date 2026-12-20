import 'package:engine/engine.dart';
import 'package:test/test.dart';

void main() {
  final clube = Gerador(21).clube(70);

  test('escala 11 atletas distintos com goleiro no gol', () {
    for (final f in Formacao.values) {
      final t = escalarAutomaticamente(clube, f);
      expect(t.titulares.toSet(), hasLength(11));
      expect(clube.atleta(t.titulares.first).posicao, Posicao.goleiro);
    }
  });

  test('prefere atletas da posição certa', () {
    final t = escalarAutomaticamente(clube, Formacao.f442);
    final atacantes =
        [t.titulares[9], t.titulares[10]].map((id) => clube.atleta(id).posicao);
    expect(atacantes, everyElement(Posicao.atacante));
  });

  test('ignora indisponíveis', () {
    final titular = escalarAutomaticamente(clube, Formacao.f442).titulares[0];
    final t =
        escalarAutomaticamente(clube, Formacao.f442, indisponiveis: {titular});
    expect(t.titulares, isNot(contains(titular)));
  });

  test('recusa elenco com menos de 11 disponíveis', () {
    final fora = clube.elenco.take(12).map((a) => a.id).toSet();
    expect(
        () => escalarAutomaticamente(clube, Formacao.f442, indisponiveis: fora),
        throwsStateError);
  });
}

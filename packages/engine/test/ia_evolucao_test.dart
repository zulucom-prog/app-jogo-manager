import 'package:engine/engine.dart';
import 'package:test/test.dart';

void main() {
  SimulacaoPartida montar(int semente) {
    final g = Gerador(semente);
    final casa = g.clube(68), fora = g.clube(66);
    return SimulacaoPartida(
      mandante: casa,
      taticaMandante: escalarAutomaticamente(casa, Formacao.f442),
      visitante: fora,
      taticaVisitante: escalarAutomaticamente(fora, Formacao.f433),
      semente: semente,
    );
  }

  /// Joga a partida com a IA decidindo pelos dois lados.
  (SimulacaoPartida, List<(int, Lado, Intervencao)>) jogarComIa(int semente) {
    final sim = montar(semente);
    final decisoes = <(int, Lado, Intervencao)>[];
    while (!sim.terminou) {
      for (final lado in Lado.values) {
        for (final d in decisoesDaIa(sim, lado)) {
          decisoes.add((sim.minuto, lado, d));
          sim.intervir(lado, d);
        }
      }
      sim.proximoMinuto();
    }
    return (sim, decisoes);
  }

  group('IA durante o jogo', () {
    test('troca cansados a partir dos 60, no máximo 3, por reserva', () {
      var algumaTroca = false;
      for (var s = 1; s <= 20; s++) {
        final (sim, decisoes) = jogarComIa(s);
        for (final lado in Lado.values) {
          final trocas = decisoes
              .where((d) => d.$2 == lado && d.$3 is Substituicao)
              .toList();
          expect(trocas.length, lessThanOrEqualTo(3));
          for (final t in trocas) {
            expect(t.$1, greaterThanOrEqualTo(60));
            expect((t.$3 as Substituicao).sai,
                isNot(sim.situacao(lado)['emCampo'][0]),
                reason: 'goleiro não é trocado por cansaço');
          }
          algumaTroca |= trocas.isNotEmpty;
        }
      }
      expect(algumaTroca, isTrue);
    });

    test('perdendo aos 70 vira ofensivo; ganhando aos 80 vira defensivo', () {
      for (var s = 1; s <= 30; s++) {
        final (_, decisoes) = jogarComIa(s);
        for (final d in decisoes.where((d) => d.$3 is MudancaTatica)) {
          final m = d.$3 as MudancaTatica;
          expect(d.$1, anyOf(70, 80));
          expect(m.estilo, d.$1 == 70 ? Estilo.ofensivo : Estilo.defensivo);
        }
      }
    });

    test('mesma partida, mesmas decisões (dá para refazer)', () {
      final (a, da) = jogarComIa(7);
      final (b, db) = jogarComIa(7);
      expect([for (final d in da) '${d.$1}${d.$3.toJson()}'],
          [for (final d in db) '${d.$1}${d.$3.toJson()}']);
      expect(
          [a.golsMandante, a.golsVisitante], [b.golsMandante, b.golsVisitante]);
    });
  });

  group('evolução entre temporadas', () {
    Atleta comIdade(int idade, {int valor = 60, int potencial = 70}) => Atleta(
          id: '1',
          nome: 'Teste',
          idade: idade,
          posicao: Posicao.meia,
          atributos: Atributos(
            finalizacao: valor,
            passe: valor,
            drible: valor,
            desarme: valor,
            marcacao: valor,
            velocidade: valor,
            fisico: valor,
            goleiro: valor,
            potencial: potencial,
          ),
        );

    test('jovem melhora sem passar do potencial; veterano cai', () {
      final jovem = evoluir(comIdade(19, valor: 69), Aleatorio(1));
      expect(jovem.idade, 20);
      expect(jovem.atributos.passe, 70);
      expect(jovem.atributos.potencial, 70);
      final veterano = evoluir(comIdade(34), Aleatorio(1));
      expect(veterano.geral, lessThan(comIdade(34).geral));
      for (var s = 0; s < 20; s++) {
        final auge = evoluir(comIdade(27), Aleatorio(s));
        expect((auge.atributos.passe - 60).abs(), lessThanOrEqualTo(1));
      }
    });

    test('mesma semente, mesma evolução', () {
      final a = evoluir(comIdade(22), Aleatorio.derivado(5, 2, 1));
      final b = evoluir(comIdade(22), Aleatorio.derivado(5, 2, 1));
      expect(a.atributos.toJson(), b.atributos.toJson());
    });
  });
}

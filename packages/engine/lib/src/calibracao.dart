import 'escalacao.dart';
import 'gerador.dart';
import 'modelos.dart';
import 'parametros.dart';
import 'partida.dart';

/// Resultado agregado de muitas partidas simuladas.
class ResumoCalibracao {
  int jogos = 0;
  int vitoriasMandante = 0;
  int empates = 0;
  int vitoriasVisitante = 0;
  int gols = 0;
  int finalizacoes = 0;
  int amarelos = 0;
  int vermelhos = 0;

  /// Jogos em que um time era claramente mais forte (diferença de nível
  /// de pelo menos 8 pontos) e quantos desses ele venceu.
  int jogosDesiguais = 0;
  int vitoriasDoMaisForte = 0;

  double get mediaGols => gols / jogos;
  double get pctMandante => 100 * vitoriasMandante / jogos;
  double get pctEmpate => 100 * empates / jogos;
  double get pctVisitante => 100 * vitoriasVisitante / jogos;
  double get mediaFinalizacoes => finalizacoes / jogos;
  double get mediaAmarelos => amarelos / jogos;
  double get pctMaisForteVence =>
      jogosDesiguais == 0 ? 0 : 100 * vitoriasDoMaisForte / jogosDesiguais;

  @override
  String toString() => '''
Jogos simulados:            $jogos
Média de gols por jogo:     ${mediaGols.toStringAsFixed(2)}
Vitórias do mandante:       ${pctMandante.toStringAsFixed(1)}%
Empates:                    ${pctEmpate.toStringAsFixed(1)}%
Vitórias do visitante:      ${pctVisitante.toStringAsFixed(1)}%
Finalizações por jogo:      ${mediaFinalizacoes.toStringAsFixed(1)}
Amarelos por jogo:          ${mediaAmarelos.toStringAsFixed(2)}
Vermelhos por jogo:         ${(vermelhos / jogos).toStringAsFixed(3)}
Mais forte vence (dif >= 8): ${pctMaisForteVence.toStringAsFixed(1)}% de $jogosDesiguais jogos''';
}

/// Simula [jogos] partidas entre clubes de níveis sorteados entre
/// [nivelMinimo] e [nivelMaximo]. Se [linhaCsv] for informado, recebe uma
/// linha por jogo (nível casa, nível fora, gols casa, gols fora).
ResumoCalibracao calibrar({
  required int jogos,
  int semente = 1,
  double nivelMinimo = 50,
  double nivelMaximo = 80,
  Parametros parametros = const Parametros(),
  void Function(String linha)? linhaCsv,
}) {
  final resumo = ResumoCalibracao();
  final g = Gerador(semente);
  final formacoes = Formacao.values;
  for (var j = 0; j < jogos; j++) {
    final r = j * 7919 + semente;
    final nCasa =
        nivelMinimo + (nivelMaximo - nivelMinimo) * ((r * 37) % 1000) / 1000;
    final nFora = nivelMinimo +
        (nivelMaximo - nivelMinimo) * ((r * 61 + 500) % 1000) / 1000;
    final casa = g.clube(nCasa);
    final fora = g.clube(nFora);
    final sim = SimulacaoPartida(
      mandante: casa,
      taticaMandante:
          escalarAutomaticamente(casa, formacoes[j % formacoes.length]),
      visitante: fora,
      taticaVisitante: escalarAutomaticamente(
          fora, formacoes[(j ~/ formacoes.length) % formacoes.length]),
      semente: semente * 1000003 + j,
      parametros: parametros,
    )..simularAteOFim();
    final gc = sim.golsMandante, gf = sim.golsVisitante;
    resumo
      ..jogos += 1
      ..gols += gc + gf
      ..finalizacoes += sim.estatisticas(Lado.mandante).finalizacoes +
          sim.estatisticas(Lado.visitante).finalizacoes
      ..amarelos += sim.estatisticas(Lado.mandante).amarelos +
          sim.estatisticas(Lado.visitante).amarelos
      ..vermelhos += sim.estatisticas(Lado.mandante).vermelhos +
          sim.estatisticas(Lado.visitante).vermelhos;
    if (gc > gf) {
      resumo.vitoriasMandante++;
    } else if (gc == gf) {
      resumo.empates++;
    } else {
      resumo.vitoriasVisitante++;
    }
    if ((nCasa - nFora).abs() >= 8) {
      resumo.jogosDesiguais++;
      if ((nCasa > nFora && gc > gf) || (nFora > nCasa && gf > gc)) {
        resumo.vitoriasDoMaisForte++;
      }
    }
    linhaCsv?.call(
        '${nCasa.toStringAsFixed(1)},${nFora.toStringAsFixed(1)},$gc,$gf');
  }
  return resumo;
}

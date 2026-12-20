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

/// Resultado agregado de temporadas simuladas em formato de liga.
class ResumoLiga extends ResumoCalibracao {
  int temporadas = 0;
  int pontosCampeao = 0;
  int pontosQuarto = 0;
  int pontosDecimoSetimo = 0;
  int pontosUltimo = 0;

  double _media(int v) => v / temporadas;

  @override
  String toString() => '''${super.toString()}
Temporadas simuladas:       $temporadas (20 clubes, turno e returno)
Pontos do campeão:          ${_media(pontosCampeao).toStringAsFixed(1)}
Pontos do 4º colocado:      ${_media(pontosQuarto).toStringAsFixed(1)}
Pontos do 17º colocado:     ${_media(pontosDecimoSetimo).toStringAsFixed(1)}
Pontos do último:           ${_media(pontosUltimo).toStringAsFixed(1)}''';
}

/// Simula [temporadas] campeonatos de 20 clubes em pontos corridos (turno e
/// returno, 380 jogos cada), com níveis entre [nivelMinimo] e [nivelMaximo].
///
/// É o cenário usado para comparar o motor com estatísticas reais de
/// campeonatos nacionais (ver docs/CALIBRACAO.md).
ResumoLiga calibrarLiga({
  required int temporadas,
  int semente = 1,
  double nivelMinimo = 56,
  double nivelMaximo = 76,
  Parametros parametros = const Parametros(),
}) {
  final resumo = ResumoLiga();
  final formacoes = Formacao.values;
  for (var t = 0; t < temporadas; t++) {
    final g = Gerador(semente * 7907 + t);
    final clubes = g.liga(20, minimo: nivelMinimo, maximo: nivelMaximo);
    final niveis = {
      for (final c in clubes)
        c.id: c.elenco.map((a) => a.geral).reduce((a, b) => a + b) /
            c.elenco.length,
    };
    final taticas = {
      for (var i = 0; i < clubes.length; i++)
        clubes[i].id:
            escalarAutomaticamente(clubes[i], formacoes[i % formacoes.length]),
    };
    final pontos = {for (final c in clubes) c.id: 0};
    var jogo = 0;
    for (final casa in clubes) {
      for (final fora in clubes) {
        if (identical(casa, fora)) continue;
        jogo++;
        final sim = SimulacaoPartida(
          mandante: casa,
          taticaMandante: taticas[casa.id]!,
          visitante: fora,
          taticaVisitante: taticas[fora.id]!,
          semente: (semente * 1000003 + t * 1009 + jogo) & 0x7FFFFFFF,
          parametros: parametros,
        )..simularAteOFim();
        final gc = sim.golsMandante, gf = sim.golsVisitante;
        final em = sim.estatisticas(Lado.mandante);
        final ev = sim.estatisticas(Lado.visitante);
        resumo
          ..jogos += 1
          ..gols += gc + gf
          ..finalizacoes += em.finalizacoes + ev.finalizacoes
          ..amarelos += em.amarelos + ev.amarelos
          ..vermelhos += em.vermelhos + ev.vermelhos;
        if (gc > gf) {
          resumo.vitoriasMandante++;
          pontos[casa.id] = pontos[casa.id]! + 3;
        } else if (gc == gf) {
          resumo.empates++;
          pontos[casa.id] = pontos[casa.id]! + 1;
          pontos[fora.id] = pontos[fora.id]! + 1;
        } else {
          resumo.vitoriasVisitante++;
          pontos[fora.id] = pontos[fora.id]! + 3;
        }
        final nc = niveis[casa.id]!, nf = niveis[fora.id]!;
        if ((nc - nf).abs() >= 8) {
          resumo.jogosDesiguais++;
          if ((nc > nf && gc > gf) || (nf > nc && gf > gc)) {
            resumo.vitoriasDoMaisForte++;
          }
        }
      }
    }
    final tabela = pontos.values.toList()..sort((a, b) => b - a);
    resumo
      ..temporadas += 1
      ..pontosCampeao += tabela[0]
      ..pontosQuarto += tabela[3]
      ..pontosDecimoSetimo += tabela[16]
      ..pontosUltimo += tabela[19];
  }
  return resumo;
}

import 'modelos.dart';
import 'partida.dart';

/// Decisões da IA durante a partida para um lado, no minuto atual (valem a
/// partir do minuto seguinte, como as do gestor).
///
/// As regras são simples e só dependem do estado da partida, então a mesma
/// situação gera sempre as mesmas decisões:
/// - a partir dos 60', troca o atleta de linha mais cansado (condição abaixo
///   de [limiteCansaco]) pelo melhor reserva para aquela vaga, uma troca por
///   minuto, até [maxTrocas];
/// - aos 70', se estiver perdendo, passa a jogar ofensivo com mais pressão;
/// - aos 80', se estiver ganhando, passa a jogar defensivo.
List<Intervencao> decisoesDaIa(
  SimulacaoPartida sim,
  Lado lado, {
  double limiteCansaco = 0.8,
  int maxTrocas = 3,
}) {
  if (sim.terminou) return const [];
  final m = sim.minuto;
  final s = sim.situacao(lado);
  final meus = lado == Lado.mandante ? sim.golsMandante : sim.golsVisitante;
  final deles = lado == Lado.mandante ? sim.golsVisitante : sim.golsMandante;
  final decisoes = <Intervencao>[];

  if (m == 70 && meus < deles && s['estilo'] != Estilo.ofensivo.name) {
    decisoes.add(const MudancaTatica(estilo: Estilo.ofensivo, pressao: 0.7));
  }
  if (m == 80 && meus > deles && s['estilo'] != Estilo.defensivo.name) {
    decisoes.add(const MudancaTatica(estilo: Estilo.defensivo));
  }

  if (m >= 60 && (s['substituicoes'] as int) < maxTrocas) {
    final formacao = Formacao.values.byName(s['formacao'] as String);
    final emCampo = (s['emCampo'] as List).cast<String?>();
    final reservas = (s['reservas'] as List).cast<String>();
    final clube = sim.clube(lado);
    int? vaga;
    var pior = limiteCansaco;
    for (var i = 1; i < 11; i++) {
      final id = emCampo[i];
      if (id == null) continue;
      final c = sim.condicao(lado, id);
      if (c < pior) {
        pior = c;
        vaga = i;
      }
    }
    if (vaga != null && reservas.isNotEmpty) {
      final posicao = formacao.posicoes[vaga];
      double valor(String id) {
        final a = clube.atleta(id);
        return a.notaNaPosicao(posicao) * a.adequacao(posicao);
      }

      final melhor = reservas.reduce((a, b) => valor(b) > valor(a) ? b : a);
      decisoes.add(Substituicao(sai: emCampo[vaga]!, entra: melhor));
    }
  }
  return decisoes;
}

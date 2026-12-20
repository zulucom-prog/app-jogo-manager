/// Pesos do motor de simulação.
///
/// Os nomes seguem as fórmulas do documento de análise (seção "Motor
/// matemático"). Os valores padrão são PROVISÓRIOS: escolhidos para dar
/// partidas plausíveis e ajustados pelo comando `calibrar`. A versão final
/// será validada contra estatísticas reais e guardada na tabela `regra`.
class Parametros {
  const Parametros({
    this.phi = 0.35,
    this.mu = 0.10,
    this.epsilon = 0.10,
    this.km = 0.025,
    this.h = 0.15,
    this.p0 = 0.19,
    this.ka = 0.015,
    this.beta0 = -2.0,
    this.beta1 = 0.015,
    this.delta0 = 0.0035,
    this.deltaP = 0.6,
    this.deltaF = 0.5,
    this.estiloAtaque = 0.08,
    this.estiloDefesa = 0.07,
    this.pressaoMeio = 0.06,
    this.taxaFalta = 0.16,
    this.taxaAmarelo = 0.17,
    this.efeitoGolNaMoral = 0.03,
  });

  /// Peso do cansaço na nota efetiva.
  final double phi;

  /// Peso da moral na nota efetiva.
  final double mu;

  /// Peso do entrosamento na força do setor.
  final double epsilon;

  /// Sensibilidade da posse à diferença de meio-campo.
  final double km;

  /// Vantagem de mando de campo (na escala logística).
  final double h;

  /// Probabilidade base de chance por minuto de posse.
  final double p0;

  /// Sensibilidade da chance à diferença ataque × defesa.
  final double ka;

  /// Conversão base de chance em gol (escala logística).
  final double beta0;

  /// Sensibilidade da conversão a finalizador × goleiro.
  final double beta1;

  /// Queda base de condição física por minuto.
  final double delta0;

  /// Quanto a pressão aumenta o cansaço.
  final double deltaP;

  /// Quanto o físico reduz o cansaço.
  final double deltaF;

  /// Ganho (ou perda) de ataque com estilo ofensivo (ou defensivo).
  final double estiloAtaque;

  /// Perda (ou ganho) de defesa com estilo ofensivo (ou defensivo).
  final double estiloDefesa;

  /// Ganho de meio-campo com pressão máxima.
  final double pressaoMeio;

  /// Probabilidade de falta por minuto.
  final double taxaFalta;

  /// Probabilidade de cartão amarelo dada uma falta (com pressão média).
  final double taxaAmarelo;

  /// Mudança de moral durante a partida a cada gol.
  final double efeitoGolNaMoral;
}

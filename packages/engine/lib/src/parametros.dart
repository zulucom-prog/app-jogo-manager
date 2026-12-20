/// Pesos do motor de simulação.
///
/// Os nomes seguem as fórmulas do documento de análise (seção "Motor
/// matemático"). Os valores padrão foram calibrados para reproduzir as
/// médias do Campeonato Brasileiro Série A de 2019 a 2024 numa liga
/// simulada de 20 clubes (ver docs/CALIBRACAO.md). Ficarão versionados na
/// tabela `regra` a partir da etapa 4.
class Parametros {
  const Parametros({
    this.phi = 0.35,
    this.mu = 0.10,
    this.epsilon = 0.10,
    this.km = 0.016,
    this.h = 0.35,
    this.p0 = 0.26,
    this.ka = 0.010,
    this.beta0 = -2.21,
    this.beta1 = 0.010,
    this.delta0 = 0.0035,
    this.deltaP = 0.6,
    this.deltaF = 0.5,
    this.estiloAtaque = 0.08,
    this.estiloDefesa = 0.07,
    this.pressaoMeio = 0.06,
    this.taxaFalta = 0.30,
    this.taxaAmarelo = 0.18,
    this.taxaVermelhoDireto = 0.003,
    this.cautelaAmarelado = 0.35,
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

  /// Probabilidade de vermelho direto dada uma falta.
  final double taxaVermelhoDireto;

  /// Fator que reduz a chance de cartão para quem já tem amarelo.
  final double cautelaAmarelado;

  /// Mudança de moral durante a partida a cada gol.
  final double efeitoGolNaMoral;

  /// Cópia com alguns pesos trocados (usado na calibração).
  Parametros copiar({
    double? km,
    double? h,
    double? p0,
    double? ka,
    double? beta0,
    double? beta1,
    double? taxaFalta,
    double? taxaAmarelo,
    double? taxaVermelhoDireto,
  }) =>
      Parametros(
        phi: phi,
        mu: mu,
        epsilon: epsilon,
        km: km ?? this.km,
        h: h ?? this.h,
        p0: p0 ?? this.p0,
        ka: ka ?? this.ka,
        beta0: beta0 ?? this.beta0,
        beta1: beta1 ?? this.beta1,
        delta0: delta0,
        deltaP: deltaP,
        deltaF: deltaF,
        estiloAtaque: estiloAtaque,
        estiloDefesa: estiloDefesa,
        pressaoMeio: pressaoMeio,
        taxaFalta: taxaFalta ?? this.taxaFalta,
        taxaAmarelo: taxaAmarelo ?? this.taxaAmarelo,
        taxaVermelhoDireto: taxaVermelhoDireto ?? this.taxaVermelhoDireto,
        cautelaAmarelado: cautelaAmarelado,
        efeitoGolNaMoral: efeitoGolNaMoral,
      );
}

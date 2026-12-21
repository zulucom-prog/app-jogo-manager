/// Modelos do universo esportivo usados pelo motor.
///
/// São dados puros, sem acesso a banco ou rede, para que o mesmo código
/// rode no servidor e no app.
library;

/// Posições em campo.
enum Posicao {
  goleiro('GOL'),
  zagueiro('ZAG'),
  lateral('LAT'),
  volante('VOL'),
  meia('MEI'),
  atacante('ATA');

  const Posicao(this.sigla);
  final String sigla;

  /// Setor do campo em que a posição joga.
  Setor get setor => switch (this) {
        Posicao.goleiro => Setor.goleiro,
        Posicao.zagueiro || Posicao.lateral => Setor.defesa,
        Posicao.volante || Posicao.meia => Setor.meio,
        Posicao.atacante => Setor.ataque,
      };
}

/// Setores usados no cálculo de força coletiva.
enum Setor { goleiro, defesa, meio, ataque }

/// Atributos esportivos, de 1 a 100.
class Atributos {
  const Atributos({
    required this.finalizacao,
    required this.passe,
    required this.drible,
    required this.desarme,
    required this.marcacao,
    required this.velocidade,
    required this.fisico,
    required this.goleiro,
    required this.potencial,
  });

  final int finalizacao;
  final int passe;
  final int drible;
  final int desarme;
  final int marcacao;
  final int velocidade;
  final int fisico;
  final int goleiro;

  /// Teto de evolução do atleta (usado a partir da etapa 6).
  final int potencial;

  Map<String, int> toJson() => {
        'finalizacao': finalizacao,
        'passe': passe,
        'drible': drible,
        'desarme': desarme,
        'marcacao': marcacao,
        'velocidade': velocidade,
        'fisico': fisico,
        'goleiro': goleiro,
        'potencial': potencial,
      };

  factory Atributos.fromJson(Map<String, dynamic> j) => Atributos(
        finalizacao: j['finalizacao'] as int,
        passe: j['passe'] as int,
        drible: j['drible'] as int,
        desarme: j['desarme'] as int,
        marcacao: j['marcacao'] as int,
        velocidade: j['velocidade'] as int,
        fisico: j['fisico'] as int,
        goleiro: j['goleiro'] as int,
        potencial: j['potencial'] as int,
      );
}

/// Atleta: dados cadastrais + atributos.
///
/// O nome é fictício e substituível; o motor só usa o [id] e os atributos.
class Atleta {
  const Atleta({
    required this.id,
    required this.nome,
    required this.idade,
    required this.posicao,
    this.secundarias = const [],
    required this.atributos,
  });

  final String id;
  final String nome;
  final int idade;
  final Posicao posicao;
  final List<Posicao> secundarias;
  final Atributos atributos;

  /// Nota do atleta jogando numa posição (0 a 100), só pelos atributos.
  double notaNaPosicao(Posicao p) {
    final a = atributos;
    return switch (p) {
      Posicao.goleiro => a.goleiro.toDouble(),
      Posicao.zagueiro =>
        0.35 * a.desarme + 0.35 * a.marcacao + 0.15 * a.fisico + 0.15 * a.passe,
      Posicao.lateral => 0.25 * a.velocidade +
          0.25 * a.marcacao +
          0.2 * a.desarme +
          0.2 * a.passe +
          0.1 * a.fisico,
      Posicao.volante =>
        0.3 * a.desarme + 0.3 * a.passe + 0.2 * a.marcacao + 0.2 * a.fisico,
      Posicao.meia => 0.4 * a.passe +
          0.3 * a.drible +
          0.2 * a.finalizacao +
          0.1 * a.velocidade,
      Posicao.atacante => 0.45 * a.finalizacao +
          0.25 * a.drible +
          0.2 * a.velocidade +
          0.1 * a.fisico,
    };
  }

  /// Adequação à posição: 1,0 na principal, menor nas secundárias e fora delas.
  double adequacao(Posicao p) {
    if (p == posicao) return 1.0;
    if (secundarias.contains(p)) return 0.92;
    if (p == Posicao.goleiro || posicao == Posicao.goleiro) return 0.35;
    if (p.setor == posicao.setor) return 0.85;
    return 0.7;
  }

  /// Nota geral na posição principal, para exibição.
  int get geral => notaNaPosicao(posicao).round();

  Map<String, dynamic> toJson() => {
        'id': id,
        'nome': nome,
        'idade': idade,
        'posicao': posicao.name,
        'secundarias': secundarias.map((p) => p.name).toList(),
        'atributos': atributos.toJson(),
      };

  factory Atleta.fromJson(Map<String, dynamic> j) => Atleta(
        id: j['id'] as String,
        nome: j['nome'] as String,
        idade: j['idade'] as int,
        posicao: Posicao.values.byName(j['posicao'] as String),
        secundarias: (j['secundarias'] as List)
            .map((s) => Posicao.values.byName(s as String))
            .toList(),
        atributos: Atributos.fromJson(
            Map<String, dynamic>.from(j['atributos'] as Map)),
      );
}

/// Clube com seu elenco.
class Clube {
  const Clube({
    required this.id,
    required this.nome,
    required this.elenco,
    this.entrosamento = 0.5,
    this.moral = 0.5,
  });

  final String id;
  final String nome;
  final List<Atleta> elenco;

  /// De 0 a 1. Cresce com minutos jogados juntos (etapa 6).
  final double entrosamento;

  /// De 0 a 1. Muda com resultados (etapa 6).
  final double moral;

  Atleta atleta(String id) => elenco.firstWhere(
        (a) => a.id == id,
        orElse: () => throw ArgumentError('Atleta $id não está no $nome'),
      );

  /// Retrato completo do clube (guardado em cada partida para o replay
  /// continuar igual mesmo depois de os atletas evoluírem).
  Map<String, dynamic> toJson() => {
        'id': id,
        'nome': nome,
        'entrosamento': entrosamento,
        'moral': moral,
        'elenco': [for (final a in elenco) a.toJson()],
      };

  factory Clube.fromJson(Map<String, dynamic> j) => Clube(
        id: j['id'] as String,
        nome: j['nome'] as String,
        entrosamento: (j['entrosamento'] as num).toDouble(),
        moral: (j['moral'] as num).toDouble(),
        elenco: [
          for (final a in j['elenco'] as List)
            Atleta.fromJson(Map<String, dynamic>.from(a as Map)),
        ],
      );
}

/// Formação tática: a lista de posições dos 11 titulares, em ordem.
enum Formacao {
  f442('4-4-2', [
    Posicao.goleiro,
    Posicao.lateral,
    Posicao.zagueiro,
    Posicao.zagueiro,
    Posicao.lateral,
    Posicao.volante,
    Posicao.volante,
    Posicao.meia,
    Posicao.meia,
    Posicao.atacante,
    Posicao.atacante,
  ]),
  f433('4-3-3', [
    Posicao.goleiro,
    Posicao.lateral,
    Posicao.zagueiro,
    Posicao.zagueiro,
    Posicao.lateral,
    Posicao.volante,
    Posicao.meia,
    Posicao.meia,
    Posicao.atacante,
    Posicao.atacante,
    Posicao.atacante,
  ]),
  f352('3-5-2', [
    Posicao.goleiro,
    Posicao.zagueiro,
    Posicao.zagueiro,
    Posicao.zagueiro,
    Posicao.meia,
    Posicao.volante,
    Posicao.volante,
    Posicao.meia,
    Posicao.meia,
    Posicao.atacante,
    Posicao.atacante,
  ]),
  f451('4-5-1', [
    Posicao.goleiro,
    Posicao.lateral,
    Posicao.zagueiro,
    Posicao.zagueiro,
    Posicao.lateral,
    Posicao.volante,
    Posicao.volante,
    Posicao.meia,
    Posicao.meia,
    Posicao.meia,
    Posicao.atacante,
  ]);

  const Formacao(this.nome, this.posicoes);
  final String nome;
  final List<Posicao> posicoes;

  /// Quantas vagas a formação tem em cada setor.
  int vagas(Setor s) => posicoes.where((p) => p.setor == s).length;
}

/// Estilo de jogo: redistribui força entre ataque e defesa.
enum Estilo { defensivo, equilibrado, ofensivo }

/// Decisões táticas de um clube para uma partida.
class Tatica {
  Tatica({
    required this.formacao,
    required List<String> titulares,
    this.estilo = Estilo.equilibrado,
    this.pressao = 0.5,
  }) : titulares = List.unmodifiable(titulares) {
    if (titulares.length != 11) {
      throw ArgumentError('A escalação precisa de 11 titulares');
    }
    if (titulares.toSet().length != 11) {
      throw ArgumentError('Há atleta repetido na escalação');
    }
    if (pressao < 0 || pressao > 1) {
      throw ArgumentError('Pressão deve ficar entre 0 e 1');
    }
  }

  final Formacao formacao;

  /// IDs dos titulares, na ordem das posições da formação.
  final List<String> titulares;
  final Estilo estilo;

  /// De 0 (recuado) a 1 (pressão alta). Pressão alta cansa mais.
  final double pressao;

  Tatica copiar({
    Formacao? formacao,
    List<String>? titulares,
    Estilo? estilo,
    double? pressao,
  }) =>
      Tatica(
        formacao: formacao ?? this.formacao,
        titulares: titulares ?? this.titulares,
        estilo: estilo ?? this.estilo,
        pressao: pressao ?? this.pressao,
      );

  Map<String, dynamic> toJson() => {
        'formacao': formacao.name,
        'titulares': titulares,
        'estilo': estilo.name,
        'pressao': pressao,
      };

  factory Tatica.fromJson(Map<String, dynamic> j) => Tatica(
        formacao: Formacao.values.byName(j['formacao'] as String),
        titulares: (j['titulares'] as List).cast<String>(),
        estilo: Estilo.values.byName(j['estilo'] as String),
        pressao: (j['pressao'] as num).toDouble(),
      );
}

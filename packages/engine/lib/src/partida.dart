import 'dart:math' as math;

import 'aleatorio.dart';
import 'modelos.dart';
import 'parametros.dart';

/// Lado do campo.
enum Lado {
  mandante,
  visitante;

  Lado get outro => this == mandante ? visitante : mandante;
}

/// Tipos de acontecimento registrados na partida.
enum TipoEvento {
  inicio,
  finalizacao,
  gol,
  falta,
  cartaoAmarelo,
  cartaoVermelho,
  substituicao,
  mudancaTatica,
  intervalo,
  fim,
}

/// Um acontecimento da partida. O app anima a partida a partir destes eventos.
class Evento {
  const Evento({
    required this.minuto,
    required this.tipo,
    this.lado,
    this.atletaId,
    this.atleta2Id,
    this.zona,
    required this.placarMandante,
    required this.placarVisitante,
    this.detalhe,
  });

  final int minuto;
  final TipoEvento tipo;
  final Lado? lado;

  /// Atleta principal (finalizador, autor da falta, quem sai na substituição).
  final String? atletaId;

  /// Atleta secundário (quem entra na substituição).
  final String? atleta2Id;

  /// Zona do campo de 1 a 18 (6 faixas no comprimento × 3 na largura),
  /// sempre vista a partir do time que ataca para a direita (o mandante).
  final int? zona;
  final int placarMandante;
  final int placarVisitante;
  final String? detalhe;

  Map<String, dynamic> toJson() => {
        'minuto': minuto,
        'tipo': tipo.name,
        if (lado != null) 'lado': lado!.name,
        if (atletaId != null) 'atletaId': atletaId,
        if (atleta2Id != null) 'atleta2Id': atleta2Id,
        if (zona != null) 'zona': zona,
        'placar': [placarMandante, placarVisitante],
        if (detalhe != null) 'detalhe': detalhe,
      };

  @override
  String toString() => '$minuto\' ${tipo.name} ${lado?.name ?? ''} '
      '${atletaId ?? ''} ${atleta2Id ?? ''} '
      '[$placarMandante x $placarVisitante]${detalhe != null ? ' $detalhe' : ''}';
}

/// Decisão do gestor durante a partida.
sealed class Intervencao {
  const Intervencao();

  /// Lê `{"tipo": "substituicao", "sai", "entra"}` ou
  /// `{"tipo": "tatica", "formacao"?, "estilo"?, "pressao"?}`.
  /// Lança [ArgumentError] se o formato for inválido.
  factory Intervencao.fromJson(Map<String, dynamic> j) {
    try {
      switch (j['tipo']) {
        case 'substituicao':
          final sai = j['sai'], entra = j['entra'];
          if (sai is! String || entra is! String) break;
          return Substituicao(sai: sai, entra: entra);
        case 'tatica':
          final f = j['formacao'], e = j['estilo'], p = j['pressao'];
          if (f == null && e == null && p == null) break;
          if (p != null && p is! num) break;
          return MudancaTatica(
            formacao: f == null ? null : Formacao.values.byName(f as String),
            estilo: e == null ? null : Estilo.values.byName(e as String),
            pressao: (p as num?)?.toDouble(),
          );
      }
    } on Object {
      // formato inválido: cai no erro abaixo
    }
    throw ArgumentError('Intervenção inválida');
  }

  Map<String, dynamic> toJson();
}

/// Troca um atleta em campo por um reserva.
class Substituicao extends Intervencao {
  const Substituicao({required this.sai, required this.entra});
  final String sai;
  final String entra;

  @override
  Map<String, dynamic> toJson() =>
      {'tipo': 'substituicao', 'sai': sai, 'entra': entra};
}

/// Muda formação, estilo e/ou pressão sem trocar atletas.
class MudancaTatica extends Intervencao {
  const MudancaTatica({this.formacao, this.estilo, this.pressao});
  final Formacao? formacao;
  final Estilo? estilo;
  final double? pressao;

  @override
  Map<String, dynamic> toJson() => {
        'tipo': 'tatica',
        if (formacao != null) 'formacao': formacao!.name,
        if (estilo != null) 'estilo': estilo!.name,
        if (pressao != null) 'pressao': pressao,
      };
}

/// Estatísticas de um time na partida.
class Estatisticas {
  int minutosDePosse = 0;
  int finalizacoes = 0;
  int gols = 0;
  int faltas = 0;
  int amarelos = 0;
  int vermelhos = 0;
  int substituicoes = 0;

  Map<String, int> toJson() => {
        'minutosDePosse': minutosDePosse,
        'finalizacoes': finalizacoes,
        'gols': gols,
        'faltas': faltas,
        'amarelos': amarelos,
        'vermelhos': vermelhos,
        'substituicoes': substituicoes,
      };
}

/// Estado de um time durante a partida.
class _Time {
  _Time(this.clube, Tatica tatica)
      : formacao = tatica.formacao,
        estilo = tatica.estilo,
        pressao = tatica.pressao,
        emCampo = List<String?>.of(tatica.titulares),
        moral = clube.moral {
    for (final id in tatica.titulares) {
      clube.atleta(id); // valida que o atleta é do clube
      condicao[id] = 1.0;
    }
    for (final a in clube.elenco) {
      condicao.putIfAbsent(a.id, () => 1.0);
    }
  }

  final Clube clube;
  Formacao formacao;
  Estilo estilo;
  double pressao;

  /// Atletas em campo, na ordem das vagas da formação. `null` = vaga vazia
  /// (atleta expulso).
  final List<String?> emCampo;
  final Map<String, double> condicao = {};
  final Map<String, int> amarelos = {};
  final Set<String> sairam = {};
  double moral;
  int gols = 0;
  final Estatisticas estat = Estatisticas();

  Atleta atleta(String id) => clube.atleta(id);
}

/// Simulação de uma partida, minuto a minuto.
///
/// Uso típico no servidor:
/// ```dart
/// final sim = SimulacaoPartida(...);
/// while (!sim.terminou) {
///   final novos = sim.proximoMinuto();  // transmitir aos clientes
///   // aplicar intervenções recebidas: sim.intervir(lado, ...)
/// }
/// ```
/// Cada minuto usa um gerador aleatório derivado de (semente, minuto), então
/// uma intervenção nunca altera o que já aconteceu e a partida inteira pode
/// ser reproduzida a partir da semente e da lista de intervenções.
class SimulacaoPartida {
  SimulacaoPartida({
    required Clube mandante,
    required Tatica taticaMandante,
    required Clube visitante,
    required Tatica taticaVisitante,
    required this.semente,
    this.parametros = const Parametros(),
    this.duracao = 90,
    this.maxSubstituicoes = 5,
  })  : _mandante = _Time(mandante, taticaMandante),
        _visitante = _Time(visitante, taticaVisitante) {
    _registrar(TipoEvento.inicio);
  }

  final int semente;
  final Parametros parametros;
  final int duracao;
  final int maxSubstituicoes;
  final _Time _mandante;
  final _Time _visitante;
  final List<Evento> _eventos = [];
  int _minuto = 0;

  /// Último minuto já simulado (0 = antes do início).
  int get minuto => _minuto;
  bool get terminou => _minuto >= duracao;
  List<Evento> get eventos => List.unmodifiable(_eventos);
  int get golsMandante => _mandante.gols;
  int get golsVisitante => _visitante.gols;
  Estatisticas estatisticas(Lado l) => _time(l).estat;

  /// Clube de um lado.
  Clube clube(Lado l) => _time(l).clube;

  /// Atletas em campo de um lado, na ordem das vagas (`null` = vaga vazia).
  List<String?> emCampo(Lado l) => List.unmodifiable(_time(l).emCampo);

  /// Condição física atual (0 a 1) de um atleta.
  double condicao(Lado l, String atletaId) => _time(l).condicao[atletaId] ?? 0;

  /// Quem teve a posse no último minuto simulado (`null` antes do início).
  Lado? get posse => _posse;
  Lado? _posse;

  /// Situação de um lado para quem acompanha ao vivo: tática atual, quem
  /// está em campo, reservas disponíveis e condição física.
  Map<String, dynamic> situacao(Lado l) {
    final t = _time(l);
    final reservas = [
      for (final a in t.clube.elenco)
        if (!t.emCampo.contains(a.id) && !t.sairam.contains(a.id)) a.id,
    ];
    return {
      'formacao': t.formacao.name,
      'estilo': t.estilo.name,
      'pressao': t.pressao,
      'emCampo': List<String?>.of(t.emCampo),
      'reservas': reservas,
      'condicao': {
        for (final id in [...t.emCampo.whereType<String>(), ...reservas])
          id: double.parse(t.condicao[id]!.toStringAsFixed(3)),
      },
      'substituicoes': t.estat.substituicoes,
      'maxSubstituicoes': maxSubstituicoes,
    };
  }

  _Time _time(Lado l) => l == Lado.mandante ? _mandante : _visitante;

  // ---------------------------------------------------------------------
  // Intervenções
  // ---------------------------------------------------------------------

  /// Aplica uma decisão do gestor. Vale a partir do próximo minuto.
  ///
  /// Lança [ArgumentError] se a decisão for inválida; nesse caso nada muda.
  void intervir(Lado lado, Intervencao i) {
    if (terminou) throw ArgumentError('A partida já terminou');
    final t = _time(lado);
    switch (i) {
      case Substituicao(:final sai, :final entra):
        if (t.estat.substituicoes >= maxSubstituicoes) {
          throw ArgumentError('Limite de $maxSubstituicoes substituições');
        }
        final vaga = t.emCampo.indexOf(sai);
        if (vaga < 0) throw ArgumentError('$sai não está em campo');
        if (!t.clube.elenco.any((a) => a.id == entra)) {
          throw ArgumentError('$entra não é do elenco');
        }
        if (t.emCampo.contains(entra)) {
          throw ArgumentError('$entra já está em campo');
        }
        if (t.sairam.contains(entra)) {
          throw ArgumentError('$entra já saiu ou foi expulso');
        }
        t.emCampo[vaga] = entra;
        t.sairam.add(sai);
        t.estat.substituicoes++;
        _registrar(TipoEvento.substituicao,
            lado: lado, atletaId: sai, atleta2Id: entra);
      case MudancaTatica(:final formacao, :final estilo, :final pressao):
        if (pressao != null && (pressao < 0 || pressao > 1)) {
          throw ArgumentError('Pressão deve ficar entre 0 e 1');
        }
        if (formacao != null && formacao != t.formacao) {
          _reorganizar(t, formacao);
        }
        if (estilo != null) t.estilo = estilo;
        if (pressao != null) t.pressao = pressao;
        _registrar(TipoEvento.mudancaTatica,
            lado: lado,
            detalhe: '${t.formacao.nome} ${t.estilo.name} '
                'pressão ${t.pressao.toStringAsFixed(2)}');
    }
  }

  /// Redistribui os atletas em campo nas vagas de uma nova formação.
  void _reorganizar(_Time t, Formacao nova) {
    final disponiveis = t.emCampo.whereType<String>().toList();
    final novas = List<String?>.filled(11, null);
    // Goleiro primeiro; depois defesa, meio e ataque. Se faltar gente
    // (expulsões), as últimas vagas de ataque ficam vazias.
    final ordem = List.generate(11, (i) => i)
      ..sort((a, b) =>
          nova.posicoes[a].setor.index.compareTo(nova.posicoes[b].setor.index));
    for (final vaga in ordem) {
      if (disponiveis.isEmpty) break;
      final pos = nova.posicoes[vaga];
      disponiveis.sort((x, y) {
        double n(String id) {
          final a = t.atleta(id);
          return a.notaNaPosicao(pos) * a.adequacao(pos);
        }

        return n(y).compareTo(n(x));
      });
      novas[vaga] = disponiveis.removeAt(0);
    }
    t.emCampo.setAll(0, novas);
    t.formacao = nova;
  }

  // ---------------------------------------------------------------------
  // Força dos times
  // ---------------------------------------------------------------------

  double _notaEfetiva(_Time t, String id, Posicao pos) {
    final p = parametros;
    final a = t.atleta(id);
    final c = t.condicao[id]!;
    return a.notaNaPosicao(pos) *
        a.adequacao(pos) *
        (1 - p.phi * (1 - c)) *
        (1 + p.mu * (t.moral - 0.5));
  }

  /// Vagas de referência por setor; mais vagas que isso reforça o setor.
  static const _vagasReferencia = {
    Setor.goleiro: 1,
    Setor.defesa: 4,
    Setor.meio: 4,
    Setor.ataque: 2,
  };

  /// Força do setor, conforme a fórmula F_S do documento.
  double forcaSetor(Lado lado, Setor setor) {
    final t = _time(lado);
    final p = parametros;
    var soma = 0.0;
    final vagas = t.formacao.vagas(setor);
    for (var i = 0; i < 11; i++) {
      final pos = t.formacao.posicoes[i];
      if (pos.setor != setor) continue;
      final id = t.emCampo[i];
      if (id != null) soma += _notaEfetiva(t, id, pos);
    }
    final media = soma / vagas;
    final volume = 1 + 0.05 * (vagas - _vagasReferencia[setor]!);
    final entrosamento = 1 + p.epsilon * (t.clube.entrosamento - 0.5);
    final tatico = switch (setor) {
      Setor.ataque => switch (t.estilo) {
          Estilo.ofensivo => 1 + p.estiloAtaque,
          Estilo.defensivo => 1 - p.estiloAtaque,
          Estilo.equilibrado => 1.0,
        },
      Setor.defesa => switch (t.estilo) {
          Estilo.ofensivo => 1 - p.estiloDefesa,
          Estilo.defensivo => 1 + p.estiloDefesa,
          Estilo.equilibrado => 1.0,
        },
      Setor.meio => 1 + p.pressaoMeio * (t.pressao - 0.5) * 2,
      Setor.goleiro => 1.0,
    };
    return media * volume * entrosamento * tatico;
  }

  // ---------------------------------------------------------------------
  // Simulação
  // ---------------------------------------------------------------------

  static double _sigmoide(double x) => 1 / (1 + math.exp(-x));

  /// Simula o próximo minuto e devolve os eventos gerados nele.
  List<Evento> proximoMinuto() {
    if (terminou) return const [];
    final inicio = _eventos.length;
    _minuto++;
    final p = parametros;
    // Sempre os mesmos 8 sorteios por minuto, na mesma ordem.
    final r = Aleatorio.derivado(semente, _minuto, 0);
    final uPosse = r.proximoDouble();
    final uChance = r.proximoDouble();
    final uFinalizador = r.proximoDouble();
    final uGol = r.proximoDouble();
    final uFalta = r.proximoDouble();
    final uFaltoso = r.proximoDouble();
    final uCartao = r.proximoDouble();
    final uZona = r.proximoDouble();

    // 1. Posse do minuto.
    final pPosseCasa = _sigmoide(p.km *
            (forcaSetor(Lado.mandante, Setor.meio) -
                forcaSetor(Lado.visitante, Setor.meio)) +
        p.h);
    final ataca = uPosse < pPosseCasa ? Lado.mandante : Lado.visitante;
    _posse = ataca;
    final defende = ataca.outro;
    final tAtk = _time(ataca);
    final tDef = _time(defende);
    tAtk.estat.minutosDePosse++;

    // 2. Chance criada.
    final pChance = math.min(
        0.6,
        p.p0 *
            math.exp(p.ka *
                (forcaSetor(ataca, Setor.ataque) -
                    forcaSetor(defende, Setor.defesa))));
    if (uChance < pChance) {
      final fin = _escolherFinalizador(tAtk, uFinalizador);
      if (fin != null) {
        final pGol = _sigmoide(p.beta0 +
            p.beta1 * (_notaFinalizacao(tAtk, fin) - _notaGoleiro(tDef)));
        final zona = _zonaAtaque(ataca, uZona);
        tAtk.estat.finalizacoes++;
        if (uGol < pGol) {
          tAtk.gols++;
          tAtk.estat.gols++;
          tAtk.moral = (tAtk.moral + p.efeitoGolNaMoral).clamp(0, 1);
          tDef.moral = (tDef.moral - p.efeitoGolNaMoral).clamp(0, 1);
          _registrar(TipoEvento.gol, lado: ataca, atletaId: fin, zona: zona);
        } else {
          _registrar(TipoEvento.finalizacao,
              lado: ataca, atletaId: fin, zona: zona);
        }
      }
    }

    // 3. Falta e cartões (cometidos pelo time que defende).
    if (uFalta < p.taxaFalta) {
      final faltoso = _escolherAleatorioEmCampo(tDef, uFaltoso);
      if (faltoso != null) {
        tDef.estat.faltas++;
        final zona = 1 + (uZona * 18).floor().clamp(0, 17);
        _registrar(TipoEvento.falta,
            lado: defende, atletaId: faltoso, zona: zona);
        final fatorPressao = 0.7 + 0.6 * tDef.pressao;
        final pVermelho = p.taxaVermelhoDireto * fatorPressao;
        // Quem já tem amarelo joga com mais cautela.
        final cautela =
            (tDef.amarelos[faltoso] ?? 0) > 0 ? p.cautelaAmarelado : 1.0;
        final pCartao = p.taxaAmarelo * fatorPressao * cautela;
        if (uCartao < pVermelho) {
          tDef.estat.vermelhos++;
          tDef.emCampo[tDef.emCampo.indexOf(faltoso)] = null;
          tDef.sairam.add(faltoso);
          _registrar(TipoEvento.cartaoVermelho,
              lado: defende, atletaId: faltoso, detalhe: 'direto');
        } else if (uCartao < pVermelho + pCartao) {
          final n = (tDef.amarelos[faltoso] ?? 0) + 1;
          tDef.amarelos[faltoso] = n;
          tDef.estat.amarelos++;
          _registrar(TipoEvento.cartaoAmarelo,
              lado: defende, atletaId: faltoso);
          if (n == 2) {
            tDef.estat.vermelhos++;
            tDef.emCampo[tDef.emCampo.indexOf(faltoso)] = null;
            tDef.sairam.add(faltoso);
            _registrar(TipoEvento.cartaoVermelho,
                lado: defende, atletaId: faltoso);
          }
        }
      }
    }

    // 4. Cansaço.
    for (final t in [_mandante, _visitante]) {
      for (final id in t.emCampo.whereType<String>()) {
        final fisico = t.atleta(id).atributos.fisico / 100;
        final queda =
            p.delta0 * (1 + p.deltaP * t.pressao) * (1 - p.deltaF * fisico);
        t.condicao[id] = math.max(0, t.condicao[id]! - queda);
      }
    }

    // 5. Intervalo e fim.
    if (_minuto == duracao ~/ 2) {
      for (final t in [_mandante, _visitante]) {
        for (final id in t.emCampo.whereType<String>()) {
          t.condicao[id] = math.min(1, t.condicao[id]! + 0.04);
        }
      }
      _registrar(TipoEvento.intervalo);
    }
    if (_minuto == duracao) _registrar(TipoEvento.fim);

    return _eventos.sublist(inicio);
  }

  /// Simula até o apito final e devolve todos os eventos.
  List<Evento> simularAteOFim() {
    while (!terminou) {
      proximoMinuto();
    }
    return eventos;
  }

  static const _pesoFinalizacao = {
    Posicao.atacante: 3.0,
    Posicao.meia: 1.6,
    Posicao.volante: 0.6,
    Posicao.lateral: 0.5,
    Posicao.zagueiro: 0.35,
    Posicao.goleiro: 0.0,
  };

  String? _escolherFinalizador(_Time t, double u) {
    final candidatos = <String>[];
    final pesos = <double>[];
    for (var i = 0; i < 11; i++) {
      final id = t.emCampo[i];
      if (id == null) continue;
      final w = _pesoFinalizacao[t.formacao.posicoes[i]]! *
          t.atleta(id).atributos.finalizacao;
      if (w <= 0) continue;
      candidatos.add(id);
      pesos.add(w);
    }
    if (candidatos.isEmpty) return null;
    final total = pesos.fold(0.0, (a, b) => a + b);
    var alvo = u * total;
    for (var i = 0; i < candidatos.length; i++) {
      alvo -= pesos[i];
      if (alvo < 0) return candidatos[i];
    }
    return candidatos.last;
  }

  String? _escolherAleatorioEmCampo(_Time t, double u) {
    final ids = t.emCampo.whereType<String>().toList();
    if (ids.isEmpty) return null;
    return ids[(u * ids.length).floor().clamp(0, ids.length - 1)];
  }

  double _notaFinalizacao(_Time t, String id) {
    final a = t.atleta(id).atributos;
    final c = t.condicao[id]!;
    return (0.7 * a.finalizacao + 0.3 * a.drible) *
        (1 - parametros.phi * (1 - c));
  }

  double _notaGoleiro(_Time t) {
    final id = t.emCampo[0];
    if (id == null) return 10; // sem goleiro em campo
    return _notaEfetiva(t, id, Posicao.goleiro);
  }

  /// Zona da finalização, no terço final do campo de quem ataca.
  int _zonaAtaque(Lado ataca, double u) {
    final linha = (u * 3).floor().clamp(0, 2); // 0..2 na largura
    final faixa = ataca == Lado.mandante ? 5 : 0; // última faixa do ataque
    return faixa * 3 + linha + 1;
  }

  void _registrar(
    TipoEvento tipo, {
    Lado? lado,
    String? atletaId,
    String? atleta2Id,
    int? zona,
    String? detalhe,
  }) {
    _eventos.add(Evento(
      minuto: _minuto,
      tipo: tipo,
      lado: lado,
      atletaId: atletaId,
      atleta2Id: atleta2Id,
      zona: zona,
      placarMandante: _mandante.gols,
      placarVisitante: _visitante.gols,
      detalhe: detalhe,
    ));
  }
}

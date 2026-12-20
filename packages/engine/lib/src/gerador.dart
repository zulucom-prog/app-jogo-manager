import 'aleatorio.dart';
import 'modelos.dart';

/// Gera clubes e atletas fictícios de forma reprodutível.
///
/// Os nomes são combinações aleatórias de listas comuns e não representam
/// pessoas reais. Podem ser substituídos depois sem afetar o motor.
class Gerador {
  Gerador(int semente) : _r = Aleatorio(semente);

  final Aleatorio _r;
  int _contadorAtletas = 0;
  int _contadorClubes = 0;

  static const _nomes = [
    'Adriano',
    'Bruno',
    'Caio',
    'Danilo',
    'Eduardo',
    'Fábio',
    'Gabriel',
    'Heitor',
    'Igor',
    'João',
    'Kauã',
    'Leandro',
    'Marcelo',
    'Nicolas',
    'Otávio',
    'Paulo',
    'Rafael',
    'Samuel',
    'Thiago',
    'Vinícius',
    'Wesley',
    'Yuri',
    'André',
    'Breno',
    'Davi',
    'Enzo',
    'Felipe',
    'Guilherme',
    'Hugo',
    'Lucas',
    'Matheus',
    'Pedro',
    'Renan',
    'Rodrigo',
    'Vitor',
    'Wagner',
  ];

  static const _sobrenomes = [
    'Almeida',
    'Barbosa',
    'Cardoso',
    'Dias',
    'Esteves',
    'Farias',
    'Gomes',
    'Henriques',
    'Lima',
    'Machado',
    'Nogueira',
    'Oliveira',
    'Pereira',
    'Queiroz',
    'Rocha',
    'Santos',
    'Teixeira',
    'Vieira',
    'Xavier',
    'Moreira',
    'Correia',
    'Freitas',
    'Ramos',
    'Siqueira',
    'Torres',
    'Viana',
    'Batista',
  ];

  static const _cidades = [
    'Vale Verde',
    'Porto Alto',
    'Serra Azul',
    'Campo Novo',
    'Rio Claro do Sul',
    'Santa Aurora',
    'Pedra Branca',
    'Lagoa Funda',
    'Monte Real',
    'Boa Vista do Norte',
    'Nova Esperança',
    'Areia Dourada',
    'Bela Colina',
    'Ponte Velha',
    'São Lírio',
    'Cachoeira Alta',
    'Mar Aberto',
    'Três Pinheiros',
    'Ouro Fino do Leste',
    'Ventania',
  ];

  static const _sufixos = [
    'Esporte Clube',
    'Futebol Clube',
    'Atlético',
    'Sport Club',
    'Esportiva',
  ];

  /// Composição padrão de um elenco: 22 atletas.
  static const composicaoElenco = {
    Posicao.goleiro: 2,
    Posicao.zagueiro: 4,
    Posicao.lateral: 4,
    Posicao.volante: 4,
    Posicao.meia: 4,
    Posicao.atacante: 4,
  };

  String _escolher(List<String> lista) => lista[_r.proximoInt(lista.length)];

  /// Ruído aproximadamente normal (soma de uniformes), média 0.
  double _ruido(double desvio) {
    var s = 0.0;
    for (var i = 0; i < 4; i++) {
      s += _r.proximoDouble();
    }
    return (s - 2) * desvio * 1.732;
  }

  int _attr(double base, double desvio) =>
      (base + _ruido(desvio)).round().clamp(1, 99);

  /// Gera um atleta da posição [posicao] com nível médio [nivel] (1 a 99).
  Atleta atleta(Posicao posicao, double nivel) {
    _contadorAtletas++;
    double foco(bool principal) => principal ? nivel + 6 : nivel - 12;
    final p = posicao;
    final atributos = Atributos(
      finalizacao: _attr(
          foco(p == Posicao.atacante || p == Posicao.meia) -
              (p == Posicao.goleiro ? 30 : 0),
          7),
      passe: _attr(foco(p == Posicao.meia || p == Posicao.volante), 7),
      drible: _attr(
          foco(p == Posicao.atacante || p == Posicao.meia) -
              (p == Posicao.goleiro ? 25 : 0),
          7),
      desarme: _attr(
          foco(p == Posicao.zagueiro ||
                  p == Posicao.volante ||
                  p == Posicao.lateral) -
              (p == Posicao.goleiro ? 25 : 0),
          7),
      marcacao: _attr(
          foco(p == Posicao.zagueiro ||
                  p == Posicao.lateral ||
                  p == Posicao.volante) -
              (p == Posicao.goleiro ? 25 : 0),
          7),
      velocidade: _attr(foco(p == Posicao.lateral || p == Posicao.atacante), 7),
      fisico: _attr(nivel, 8),
      goleiro: p == Posicao.goleiro ? _attr(nivel + 6, 6) : _attr(8, 4),
      potencial: _attr(nivel + 8, 8),
    );
    final secundarias = <Posicao>[
      if (p == Posicao.lateral && _r.chance(0.4)) Posicao.zagueiro,
      if (p == Posicao.volante && _r.chance(0.5)) Posicao.meia,
      if (p == Posicao.meia && _r.chance(0.4)) Posicao.atacante,
      if (p == Posicao.atacante && _r.chance(0.3)) Posicao.meia,
      if (p == Posicao.zagueiro && _r.chance(0.3)) Posicao.volante,
    ];
    return Atleta(
      id: 'a$_contadorAtletas',
      nome: '${_escolher(_nomes)} ${_escolher(_sobrenomes)}',
      idade: 17 + _r.proximoInt(18),
      posicao: p,
      secundarias: secundarias,
      atributos: atributos,
    );
  }

  /// Gera um clube fictício com elenco completo de nível médio [nivel].
  Clube clube(double nivel, {String? nome}) {
    _contadorClubes++;
    final elenco = <Atleta>[
      for (final e in composicaoElenco.entries)
        for (var i = 0; i < e.value; i++)
          // Reservas um pouco abaixo dos titulares.
          atleta(e.key, i < (e.value / 2).ceil() ? nivel : nivel - 5),
    ];
    return Clube(
      id: 'c$_contadorClubes',
      nome: nome ?? '${_escolher(_sufixos)} ${_escolher(_cidades)}',
      elenco: elenco,
    );
  }

  /// Gera [quantidade] clubes com níveis espalhados entre [minimo] e [maximo].
  List<Clube> liga(int quantidade, {double minimo = 50, double maximo = 78}) {
    final nomesUsados = <String>{};
    final clubes = <Clube>[];
    for (var i = 0; i < quantidade; i++) {
      final nivel = minimo + (maximo - minimo) * _r.proximoDouble();
      var c = clube(nivel);
      // Evita nomes repetidos na mesma liga.
      while (nomesUsados.contains(c.nome)) {
        c = Clube(
            id: c.id,
            nome: '${_escolher(_sufixos)} ${_escolher(_cidades)}',
            elenco: c.elenco);
      }
      nomesUsados.add(c.nome);
      clubes.add(c);
    }
    return clubes;
  }
}

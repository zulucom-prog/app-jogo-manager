/// Gerador de números aleatórios reprodutível.
///
/// O motor nunca usa `dart:math Random()` sem semente. Cada sorteio é
/// derivado de (semente da partida, minuto, etapa), de modo que:
///  * a mesma partida pode ser reproduzida exatamente;
///  * uma intervenção no minuto 60 não altera nenhum sorteio anterior.
///
/// Implementação: Mulberry32 com mistura MurmurHash3, usando só aritmética
/// de 32 bits. Assim o resultado é idêntico no servidor (Dart VM), no app
/// nativo e no app web (JavaScript). Sementes são inteiros de 32 bits.
class Aleatorio {
  Aleatorio(int semente) : _estado = semente & _mascara;

  /// Cria um gerador independente para um ponto específico da partida.
  factory Aleatorio.derivado(int semente, int minuto, int etapa) {
    final s = _misturar(_misturar(_misturar(semente & _mascara) ^ minuto) ^
        _misturar(etapa + 0x9E3779B9));
    return Aleatorio(s);
  }

  static const int _mascara = 0xFFFFFFFF;
  int _estado;

  /// Multiplicação de 32 bits sem perda de precisão no JavaScript.
  static int _mult32(int a, int b) {
    final aAlto = (a >>> 16) & 0xFFFF, aBaixo = a & 0xFFFF;
    final bAlto = (b >>> 16) & 0xFFFF, bBaixo = b & 0xFFFF;
    final cruzado = ((aAlto * bBaixo + aBaixo * bAlto) & 0xFFFF) * 0x10000;
    return (aBaixo * bBaixo + cruzado) & _mascara;
  }

  static int _misturar(int x) {
    x &= _mascara;
    x ^= x >>> 16;
    x = _mult32(x, 0x85EBCA6B);
    x ^= x >>> 13;
    x = _mult32(x, 0xC2B2AE35);
    x ^= x >>> 16;
    return x & _mascara;
  }

  int _proximo32() {
    _estado = (_estado + 0x6D2B79F5) & _mascara;
    var t = _estado;
    t = _mult32(t ^ (t >>> 15), t | 1);
    t = (t ^ ((t + _mult32(t ^ (t >>> 7), t | 61)) & _mascara)) & _mascara;
    return (t ^ (t >>> 14)) & _mascara;
  }

  /// Número real uniforme em [0, 1), com 53 bits de precisão.
  double proximoDouble() {
    final alto = _proximo32() >>> 5; // 27 bits
    final baixo = _proximo32() >>> 6; // 26 bits
    return (alto * 67108864.0 + baixo) / 9007199254740992.0;
  }

  /// Inteiro uniforme em [0, limite).
  int proximoInt(int limite) {
    if (limite <= 0) {
      throw ArgumentError.value(limite, 'limite', 'deve ser positivo');
    }
    return (proximoDouble() * limite).floor();
  }

  /// Retorna verdadeiro com probabilidade [p].
  bool chance(double p) => proximoDouble() < p;
}

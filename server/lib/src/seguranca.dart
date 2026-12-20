import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Funções de senha e token.
///
/// Senhas: PBKDF2-HMAC-SHA256 com sal aleatório. O texto guardado no banco
/// tem o formato `pbkdf2$iteracoes$sal$hash` (sal e hash em base64), para
/// permitir aumentar as iterações no futuro sem quebrar senhas antigas.
class Seguranca {
  Seguranca({this.iteracoes = 60000});

  final int iteracoes;
  static final _aleatorio = Random.secure();

  static Uint8List bytesAleatorios(int n) =>
      Uint8List.fromList(List.generate(n, (_) => _aleatorio.nextInt(256)));

  String gerarHashSenha(String senha) {
    final sal = bytesAleatorios(16);
    final hash = _pbkdf2(utf8.encode(senha), sal, iteracoes);
    return 'pbkdf2\$$iteracoes\$${base64Encode(sal)}\$${base64Encode(hash)}';
  }

  bool conferirSenha(String senha, String guardado) {
    final partes = guardado.split('\$');
    if (partes.length != 4 || partes[0] != 'pbkdf2') return false;
    final it = int.parse(partes[1]);
    final sal = base64Decode(partes[2]);
    final esperado = base64Decode(partes[3]);
    final obtido = _pbkdf2(utf8.encode(senha), sal, it);
    // Comparação em tempo constante.
    if (obtido.length != esperado.length) return false;
    var dif = 0;
    for (var i = 0; i < obtido.length; i++) {
      dif |= obtido[i] ^ esperado[i];
    }
    return dif == 0;
  }

  /// Token de sessão entregue ao app (só o hash fica no banco).
  static String gerarToken() => base64UrlEncode(bytesAleatorios(32));

  static String hashToken(String token) =>
      sha256.convert(utf8.encode(token)).toString();

  /// Código de convite curto, sem letras ou números ambíguos (0/O, 1/I/L).
  static String gerarCodigoConvite([int tamanho = 6]) {
    const letras = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
    return List.generate(
        tamanho, (_) => letras[_aleatorio.nextInt(letras.length)]).join();
  }

  static List<int> _pbkdf2(List<int> senha, List<int> sal, int iteracoes) {
    final hmac = Hmac(sha256, senha);
    // Um bloco de 32 bytes é suficiente para SHA-256.
    var u = hmac.convert([...sal, 0, 0, 0, 1]).bytes;
    final resultado = List<int>.of(u);
    for (var i = 1; i < iteracoes; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < resultado.length; j++) {
        resultado[j] ^= u[j];
      }
    }
    return resultado;
  }
}

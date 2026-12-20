import 'package:shared_preferences/shared_preferences.dart';

/// Guarda o token de login no aparelho, para não pedir senha toda vez.
class ArmazemSessao {
  static const _chave = 'token_sessao';

  Future<String?> ler() async =>
      (await SharedPreferences.getInstance()).getString(_chave);

  Future<void> salvar(String token) async =>
      (await SharedPreferences.getInstance()).setString(_chave, token);

  Future<void> apagar() async =>
      (await SharedPreferences.getInstance()).remove(_chave);
}

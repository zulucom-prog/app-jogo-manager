import 'package:shared_preferences/shared_preferences.dart';

/// Guarda o token de login no aparelho, para não pedir senha toda vez.
class ArmazemSessao {
  static const _chave = 'token_sessao';
  static const _chaveServidor = 'endereco_servidor';

  Future<String?> ler() async =>
      (await SharedPreferences.getInstance()).getString(_chave);

  Future<void> salvar(String token) async =>
      (await SharedPreferences.getInstance()).setString(_chave, token);

  Future<void> apagar() async =>
      (await SharedPreferences.getInstance()).remove(_chave);

  /// Endereço do servidor escolhido na tela de login (app instalado).
  Future<String?> lerServidor() async =>
      (await SharedPreferences.getInstance()).getString(_chaveServidor);

  Future<void> salvarServidor(String endereco) async =>
      (await SharedPreferences.getInstance()).setString(
        _chaveServidor,
        endereco,
      );
}

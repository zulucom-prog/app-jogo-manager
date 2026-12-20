import 'dart:convert';

import 'package:http/http.dart' as http;

/// Resultado da verificação de saúde do servidor.
class Saude {
  const Saude({required this.ok, required this.mensagem, this.versaoMotor});

  final bool ok;
  final String mensagem;
  final String? versaoMotor;
}

/// Cliente HTTP da API. Recebe o `http.Client` de fora para poder ser
/// testado sem servidor de verdade.
class ClienteApi {
  ClienteApi(this.endereco, {http.Client? cliente})
      : _cliente = cliente ?? http.Client();

  final String endereco;
  final http.Client _cliente;

  Future<Saude> verificarSaude() async {
    try {
      final resp = await _cliente
          .get(Uri.parse('$endereco/saude'))
          .timeout(const Duration(seconds: 5));
      final corpo = jsonDecode(resp.body) as Map<String, dynamic>;
      final ok = resp.statusCode == 200 && corpo['status'] == 'ok';
      return Saude(
        ok: ok,
        mensagem: ok
            ? 'Servidor e banco funcionando'
            : 'Servidor respondeu, mas o banco está indisponível',
        versaoMotor: corpo['versaoMotor'] as String?,
      );
    } catch (_) {
      return const Saude(
        ok: false,
        mensagem: 'Não foi possível falar com o servidor',
      );
    }
  }
}

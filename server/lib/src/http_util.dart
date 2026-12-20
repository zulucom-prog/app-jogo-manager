import 'dart:convert';

import 'package:shelf/shelf.dart';

/// Erro com status HTTP e mensagem em português para o app mostrar.
class ErroApi implements Exception {
  ErroApi(this.status, this.mensagem);
  final int status;
  final String mensagem;

  @override
  String toString() => 'ErroApi($status, $mensagem)';
}

Response respostaJson(Object? corpo, {int status = 200}) => Response(
      status,
      body: jsonEncode(corpo),
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

/// Lê o corpo JSON da requisição como mapa, ou lança 400.
Future<Map<String, dynamic>> lerJson(Request req) async {
  try {
    final texto = await req.readAsString();
    final dados = jsonDecode(texto.isEmpty ? '{}' : texto);
    if (dados is Map<String, dynamic>) return dados;
  } on FormatException {
    // cai no erro abaixo
  }
  throw ErroApi(400, 'Corpo da requisição deve ser um JSON válido');
}

/// Converte [ErroApi] em resposta JSON `{"erro": "..."}`.
Middleware tratarErros() => (inner) => (req) async {
      try {
        return await inner(req);
      } on ErroApi catch (e) {
        return respostaJson({'erro': e.mensagem}, status: e.status);
      }
    };

T campo<T>(Map<String, dynamic> dados, String nome) {
  final v = dados[nome];
  if (v is T) return v;
  throw ErroApi(400, 'Campo "$nome" ausente ou inválido');
}

T? campoOpcional<T>(Map<String, dynamic> dados, String nome) {
  final v = dados[nome];
  if (v == null) return null;
  if (v is T) return v;
  throw ErroApi(400, 'Campo "$nome" inválido');
}

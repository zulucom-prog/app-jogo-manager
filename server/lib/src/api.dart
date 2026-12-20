import 'dart:convert';

import 'package:engine/engine.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

/// Monta as rotas HTTP da API.
///
/// Etapa 0: apenas `GET /saude`, que o app usa para mostrar se o servidor
/// e o banco estão funcionando.
Handler criarApi(Pool<void> banco) {
  final router = Router()
    ..get('/saude', (Request req) async {
      var bancoOk = true;
      try {
        await banco.execute('SELECT 1');
      } catch (_) {
        bancoOk = false;
      }
      return _json(
        {
          'status': bancoOk ? 'ok' : 'degradado',
          'banco': bancoOk ? 'ok' : 'indisponivel',
          'versaoMotor': versaoMotor,
        },
        status: bancoOk ? 200 : 503,
      );
    });

  return const Pipeline()
      .addMiddleware(logRequests())
      .addMiddleware(_cors())
      .addHandler(router.call);
}

Response _json(Object corpo, {int status = 200}) => Response(
      status,
      body: jsonEncode(corpo),
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

/// Permite chamadas do app rodando no navegador durante o desenvolvimento.
Middleware _cors() {
  const cabecalhos = {
    'access-control-allow-origin': '*',
    'access-control-allow-methods': 'GET, POST, PUT, DELETE, OPTIONS',
    'access-control-allow-headers': 'content-type, authorization',
  };
  return (inner) => (req) async {
        if (req.method == 'OPTIONS') {
          return Response.ok(null, headers: cabecalhos);
        }
        final resp = await inner(req);
        return resp.change(headers: cabecalhos);
      };
}

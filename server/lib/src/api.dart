import 'package:engine/engine.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'contas.dart';
import 'http_util.dart';
import 'ligas.dart';
import 'partidas.dart';
import 'seguranca.dart';
import 'taticas.dart';
import 'transmissao.dart';

/// Monta as rotas HTTP da API.
///
/// Rotas públicas: `GET /saude`, `POST /contas`, `POST /sessoes`.
/// As demais exigem `Authorization: Bearer <token>`.
Handler criarApi(
  Pool<void> banco, {
  Seguranca? seguranca,
  String urlApp = 'http://localhost:5000',
}) {
  final contas = Contas(banco, seguranca ?? Seguranca());
  final ligas = Ligas(banco, urlApp: urlApp);
  final taticas = Taticas(banco);
  final partidas = Partidas(banco, ligas);
  final router = Router()
    ..get('/saude', (Request req) async {
      var bancoOk = true;
      try {
        await banco.execute('SELECT 1');
      } catch (_) {
        bancoOk = false;
      }
      return respostaJson(
        {
          'status': bancoOk ? 'ok' : 'degradado',
          'banco': bancoOk ? 'ok' : 'indisponivel',
          'versaoMotor': versaoMotor,
        },
        status: bancoOk ? 200 : 503,
      );
    })
    ..post(
        '/contas',
        (Request req) async => respostaJson(
            await contas.cadastrar(await lerJson(req)),
            status: 201))
    ..post(
        '/sessoes',
        (Request req) async =>
            respostaJson(await contas.entrar(await lerJson(req))))
    ..get('/eu', (Request req) async {
      final id = await contas.autenticar(req);
      return respostaJson(await contas.usuario(id));
    })
    ..get('/ligas', (Request req) async {
      final id = await contas.autenticar(req);
      return respostaJson(await ligas.minhas(id));
    })
    ..post('/ligas', (Request req) async {
      final id = await contas.autenticar(req);
      return respostaJson(await ligas.criar(id, await lerJson(req)),
          status: 201);
    })
    ..get('/ligas/<id|[0-9]+>', (Request req, String ligaId) async {
      final id = await contas.autenticar(req);
      return respostaJson(await ligas.detalhes(id, int.parse(ligaId)));
    })
    ..post('/ligas/<id|[0-9]+>/iniciar', (Request req, String ligaId) async {
      final id = await contas.autenticar(req);
      return respostaJson(
          await partidas.iniciar(id, int.parse(ligaId), await lerJson(req)));
    })
    ..get('/ligas/<id|[0-9]+>/classificacao',
        (Request req, String ligaId) async {
      final id = await contas.autenticar(req);
      return respostaJson(await partidas.classificacao(id, int.parse(ligaId),
          temporada: _temporada(req)));
    })
    ..get('/ligas/<id|[0-9]+>/partidas', (Request req, String ligaId) async {
      final id = await contas.autenticar(req);
      return respostaJson(await partidas.calendario(id, int.parse(ligaId),
          temporada: _temporada(req)));
    })
    ..get('/ligas/<id|[0-9]+>/temporadas', (Request req, String ligaId) async {
      final id = await contas.autenticar(req);
      return respostaJson(await partidas.temporadas(id, int.parse(ligaId)));
    })
    ..delete('/ligas/<id|[0-9]+>/aviso', (Request req, String ligaId) async {
      final id = await contas.autenticar(req);
      await ligas.dispensarAviso(id, int.parse(ligaId));
      return respostaJson({'ok': true});
    })
    // Gestor deixa o clube: a IA assume e o clube fica livre no convite.
    ..post('/ligas/<id|[0-9]+>/sair', (Request req, String ligaId) async {
      final id = await contas.autenticar(req);
      return respostaJson(await ligas.sair(id, int.parse(ligaId)));
    })
    ..get('/partidas/<id|[0-9]+>/ao-vivo', (Request req, String pid) async {
      final id = await contas.autenticar(req);
      final desde = int.tryParse(req.url.queryParameters['desde'] ?? '') ?? 0;
      return respostaJson(
          await partidas.aoVivo(id, int.parse(pid), desde: desde));
    })
    // WebSocket: o token vai na URL porque o navegador não envia cabeçalhos.
    ..get('/partidas/<id|[0-9]+>/ao-vivo/ws', (Request req, String pid) async {
      final id =
          await contas.autenticarToken(req.url.queryParameters['token'] ?? '');
      final partidaId = int.parse(pid);
      await partidas.aoVivo(id, partidaId); // 403/404 antes de abrir
      return webSocketHandler((WebSocketChannel ws, String? _) {
        transmitirAoVivo(ws, partidas, id, partidaId,
            aoAssistir: () => contas.registrarAtividade(id));
      })(req);
    })
    ..post('/partidas/<id|[0-9]+>/intervencoes',
        (Request req, String pid) async {
      final id = await contas.autenticar(req);
      return respostaJson(
          await partidas.intervir(id, int.parse(pid), await lerJson(req)),
          status: 202);
    })
    ..get('/partidas/<id|[0-9]+>', (Request req, String partidaId) async {
      final id = await contas.autenticar(req);
      return respostaJson(await partidas.detalhes(id, int.parse(partidaId)));
    })
    ..get('/convites/<codigo>', (Request req, String codigo) async {
      await contas.autenticar(req);
      return respostaJson(await ligas.previaConvite(codigo));
    })
    ..post('/convites/<codigo>/entrar', (Request req, String codigo) async {
      final id = await contas.autenticar(req);
      return respostaJson(await ligas.entrar(id, codigo, await lerJson(req)));
    })
    ..get('/clubes/<id|[0-9]+>/elenco', (Request req, String clubeId) async {
      final id = await contas.autenticar(req);
      return respostaJson(await ligas.elenco(id, int.parse(clubeId)));
    })
    ..get('/clubes/<id|[0-9]+>/tatica', (Request req, String clubeId) async {
      final id = await contas.autenticar(req);
      return respostaJson(await taticas.consultar(id, int.parse(clubeId)));
    })
    ..put('/clubes/<id|[0-9]+>/tatica', (Request req, String clubeId) async {
      final id = await contas.autenticar(req);
      return respostaJson(
          await taticas.salvar(id, int.parse(clubeId), await lerJson(req)));
    })
    ..post('/clubes/<id|[0-9]+>/tatica/sugestao',
        (Request req, String clubeId) async {
      final id = await contas.autenticar(req);
      return respostaJson(
          await taticas.sugerir(id, int.parse(clubeId), await lerJson(req)));
    });

  return const Pipeline()
      .addMiddleware(logRequests())
      .addMiddleware(_cors())
      .addMiddleware(tratarErros())
      .addHandler(router.call);
}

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

/// Número da temporada pedido em `?temporada=N` (nulo = atual).
int? _temporada(Request req) =>
    int.tryParse(req.url.queryParameters['temporada'] ?? '');

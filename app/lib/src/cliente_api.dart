import 'dart:convert';

import 'package:http/http.dart' as http;

/// Resultado da verificação de saúde do servidor.
class Saude {
  const Saude({required this.ok, required this.mensagem, this.versaoMotor});

  final bool ok;
  final String mensagem;
  final String? versaoMotor;
}

/// Erro devolvido pela API, com mensagem pronta para mostrar ao usuário.
class ErroApi implements Exception {
  ErroApi(this.status, this.mensagem);
  final int status;
  final String mensagem;

  @override
  String toString() => mensagem;
}

/// Cliente HTTP da API. Recebe o `http.Client` de fora para poder ser
/// testado sem servidor de verdade.
class ClienteApi {
  ClienteApi(this.endereco, {http.Client? cliente})
    : _cliente = cliente ?? http.Client();

  /// Endereço do servidor. Pode mudar na tela de login (app instalado).
  String endereco;
  final http.Client _cliente;

  /// Token da sessão atual (definido após login ou cadastro).
  String? token;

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

  Future<dynamic> _chamar(
    String metodo,
    String caminho, [
    Map<String, dynamic>? corpo,
  ]) async {
    final req = http.Request(metodo, Uri.parse('$endereco$caminho'));
    req.headers['content-type'] = 'application/json';
    if (token != null) req.headers['authorization'] = 'Bearer $token';
    if (corpo != null) req.body = jsonEncode(corpo);
    final http.Response resp;
    try {
      resp = await http.Response.fromStream(
        await _cliente.send(req).timeout(const Duration(seconds: 15)),
      );
    } catch (_) {
      throw ErroApi(0, 'Não foi possível falar com o servidor');
    }
    final dados = resp.body.isEmpty
        ? null
        : jsonDecode(utf8.decode(resp.bodyBytes));
    if (resp.statusCode >= 400) {
      final msg = dados is Map && dados['erro'] is String
          ? dados['erro'] as String
          : 'Erro ${resp.statusCode}';
      throw ErroApi(resp.statusCode, msg);
    }
    return dados;
  }

  Future<Map<String, dynamic>> cadastrar(
    String nome,
    String email,
    String senha,
  ) async {
    final r = await _chamar('POST', '/contas', {
      'nome': nome,
      'email': email,
      'senha': senha,
    }) as Map<String, dynamic>;
    token = r['token'] as String;
    return r;
  }

  Future<Map<String, dynamic>> entrar(String email, String senha) async {
    final r = await _chamar('POST', '/sessoes', {
      'email': email,
      'senha': senha,
    }) as Map<String, dynamic>;
    token = r['token'] as String;
    return r;
  }

  Future<Map<String, dynamic>> eu() async =>
      await _chamar('GET', '/eu') as Map<String, dynamic>;

  Future<List<Map<String, dynamic>>> minhasLigas() async =>
      (await _chamar('GET', '/ligas') as List).cast<Map<String, dynamic>>();

  Future<Map<String, dynamic>> criarLiga({
    required String nome,
    required int quantidadeClubes,
    required bool completarComIa,
    required int saldoInicial,
    required List<int> diasDaSemana,
    required String horario,
    int? duracaoPartidaMinutos,
  }) async => await _chamar('POST', '/ligas', {
    'nome': nome,
    'quantidadeClubes': quantidadeClubes,
    'completarComIa': completarComIa,
    'saldoInicial': saldoInicial,
    'diasDaSemana': diasDaSemana,
    'horario': horario,
    'duracaoPartidaMinutos': ?duracaoPartidaMinutos,
  }) as Map<String, dynamic>;

  Future<Map<String, dynamic>> detalhesLiga(int id) async =>
      await _chamar('GET', '/ligas/$id') as Map<String, dynamic>;

  Future<Map<String, dynamic>> previaConvite(String codigo) async =>
      await _chamar('GET', '/convites/${codigo.trim().toUpperCase()}')
          as Map<String, dynamic>;

  Future<Map<String, dynamic>> assumirClube(String codigo, int clubeId) async =>
      await _chamar('POST', '/convites/${codigo.trim().toUpperCase()}/entrar', {
        'clubeId': clubeId,
      }) as Map<String, dynamic>;

  Future<Map<String, dynamic>> elenco(int clubeId) async =>
      await _chamar('GET', '/clubes/$clubeId/elenco') as Map<String, dynamic>;

  Future<Map<String, dynamic>> tatica(int clubeId) async =>
      await _chamar('GET', '/clubes/$clubeId/tatica') as Map<String, dynamic>;

  Future<Map<String, dynamic>> salvarTatica(
    int clubeId,
    Map<String, dynamic> tatica,
  ) async =>
      await _chamar('PUT', '/clubes/$clubeId/tatica', tatica)
          as Map<String, dynamic>;

  Future<Map<String, dynamic>> iniciarLiga(
    int ligaId, {
    int? intervaloMinutos,
  }) async => await _chamar('POST', '/ligas/$ligaId/iniciar', {
    'intervaloMinutos': ?intervaloMinutos,
  }) as Map<String, dynamic>;

  Future<List<Map<String, dynamic>>> classificacao(
    int ligaId, {
    int? temporada,
  }) async => (await _chamar(
    'GET',
    '/ligas/$ligaId/classificacao'
        '${temporada == null ? '' : '?temporada=$temporada'}',
  ) as List).cast<Map<String, dynamic>>();

  Future<List<Map<String, dynamic>>> temporadas(int ligaId) async =>
      (await _chamar('GET', '/ligas/$ligaId/temporadas') as List)
          .cast<Map<String, dynamic>>();

  Future<void> dispensarAviso(int ligaId) =>
      _chamar('DELETE', '/ligas/$ligaId/aviso');

  /// Deixa o clube: a IA assume e o clube fica livre para outra pessoa.
  Future<Map<String, dynamic>> sairDaLiga(int ligaId) async =>
      await _chamar('POST', '/ligas/$ligaId/sair') as Map<String, dynamic>;

  Future<Map<String, dynamic>> calendario(int ligaId) async =>
      await _chamar('GET', '/ligas/$ligaId/partidas') as Map<String, dynamic>;

  Future<Map<String, dynamic>> partida(int partidaId) async =>
      await _chamar('GET', '/partidas/$partidaId') as Map<String, dynamic>;

  Future<Map<String, dynamic>> aoVivo(int partidaId, {int desde = 0}) async =>
      await _chamar('GET', '/partidas/$partidaId/ao-vivo?desde=$desde')
          as Map<String, dynamic>;

  Future<Map<String, dynamic>> intervir(
    int partidaId,
    Map<String, dynamic> pedido,
  ) async =>
      await _chamar('POST', '/partidas/$partidaId/intervencoes', pedido)
          as Map<String, dynamic>;

  /// Endereço do WebSocket da partida ao vivo (o token vai na URL).
  Uri enderecoAoVivo(int partidaId) {
    final base = Uri.parse(endereco);
    return base.replace(
      scheme: base.scheme == 'https' ? 'wss' : 'ws',
      path: '${base.path}/partidas/$partidaId/ao-vivo/ws',
      queryParameters: {'token': token ?? ''},
    );
  }
}

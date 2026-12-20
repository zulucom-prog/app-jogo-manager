import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import 'partidas.dart';

/// Envia a partida ao vivo por WebSocket.
///
/// A cada [intervalo] lê o banco e, se algo mudou (lances novos, minuto,
/// situação ou pedidos do gestor), manda uma mensagem JSON com o mesmo
/// formato de `GET /partidas/{id}/ao-vivo`. A primeira mensagem traz tudo
/// desde o início (inclusive os nomes); as seguintes, só os lances novos.
/// Fecha a conexão depois de mandar o apito final. [aoAssistir] é chamada a
/// cada 30 segundos de conexão aberta.
///
/// O worker e a API são processos separados; ler o banco a cada meio
/// segundo é simples e suficiente para a prova de conceito.
Future<void> transmitirAoVivo(
  WebSocketChannel ws,
  Partidas partidas,
  int usuarioId,
  int partidaId, {
  Duration intervalo = const Duration(milliseconds: 500),
  Future<void> Function()? aoAssistir,
}) async {
  var aberta = true;
  unawaited(ws.stream.drain<void>().whenComplete(() => aberta = false));
  var desde = 0;
  var primeira = true;
  String? ultimoRetrato;
  var ultimaAtividade = DateTime.now();
  try {
    while (aberta) {
      // Quem está assistindo está usando o app (conta para a ausência).
      if (aoAssistir != null &&
          DateTime.now().difference(ultimaAtividade).inSeconds >= 30) {
        ultimaAtividade = DateTime.now();
        await aoAssistir();
      }
      final r = await partidas.aoVivo(usuarioId, partidaId, desde: desde);
      final retrato = jsonEncode([
        r['estado'],
        r['minuto'],
        r['situacao'],
        r['meusPedidos'],
      ]);
      final eventos = r['eventos'] as List;
      if (primeira || eventos.isNotEmpty || retrato != ultimoRetrato) {
        ws.sink.add(jsonEncode(r));
        primeira = false;
        ultimoRetrato = retrato;
        desde = r['proximaSequencia'] as int;
      }
      if (r['estado'] == 'encerrada') break;
      await Future<void>.delayed(intervalo);
    }
  } catch (e) {
    if (aberta) ws.sink.add(jsonEncode({'erro': 'Transmissão interrompida'}));
  } finally {
    await ws.sink.close();
  }
}

import 'dart:io';

import 'package:servidor/servidor.dart';
import 'package:shelf/shelf_io.dart' as io;

/// Inicia a API. Aplica as migrações pendentes antes de aceitar conexões.
Future<void> main() async {
  final config = Config.doAmbiente();
  final banco = abrirBanco(config);
  await aguardarBanco(banco);
  final aplicadas = await aplicarMigracoes(banco, config.pastaMigracoes);
  if (aplicadas.isNotEmpty) print('Migrações aplicadas: $aplicadas');

  final servidor = await io.serve(
    criarApi(banco, urlApp: config.urlApp),
    InternetAddress.anyIPv4,
    config.portaApi,
  );
  print('API ouvindo em http://localhost:${servidor.port}');
}

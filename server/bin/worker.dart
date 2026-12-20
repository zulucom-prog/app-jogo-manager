import 'dart:io';

import 'package:servidor/servidor.dart';

/// Inicia o worker que executa as tarefas agendadas.
Future<void> main() async {
  final config = Config.doAmbiente();
  final banco = abrirBanco(config);
  await aguardarBanco(banco);
  // Garante que as tabelas existem mesmo se o worker subir antes da API.
  await aplicarMigracoes(banco, config.pastaMigracoes);

  final id = '${Platform.localHostname}-$pid';
  print('Worker $id iniciado.');
  await Worker(Fila(banco), id).rodar();
}

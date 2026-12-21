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
  final partidas = Partidas(banco, Ligas(banco, urlApp: config.urlApp));
  final temporadas = Temporadas(banco, partidas);
  await Worker(Fila(banco), id, executores: {
    'ping': (t) async => print('[worker] ping: ${t.dados}'),
    Partidas.tarefaSimular: (t) async {
      await partidas.executar(t);
      print('[worker] partida ${t.dados['partidaId']} simulada');
    },
    Partidas.tarefaVirarTemporada: (t) async {
      await temporadas.virar(t);
      print(
          '[worker] temporada virada (competição ${t.dados['competicaoId']})');
    },
  }).rodar();
}

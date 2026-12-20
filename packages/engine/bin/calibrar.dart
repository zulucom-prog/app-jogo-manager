import 'dart:io';

import 'package:engine/engine.dart';

/// Simula temporadas completas de uma liga de 20 clubes (turno e returno) e
/// mostra as estatísticas agregadas, para comparar com campeonatos reais.
/// Referências e metas: docs/CALIBRACAO.md.
///
/// Uso (dentro de packages/engine):
///   dart run bin/calibrar.dart          20 temporadas (7.600 jogos)
///   dart run bin/calibrar.dart 5        5 temporadas
void main(List<String> args) {
  final temporadas = args.isNotEmpty ? int.parse(args[0]) : 20;
  final cronometro = Stopwatch()..start();
  final resumo = calibrarLiga(temporadas: temporadas);
  stdout.writeln(resumo);
  stdout.writeln('Tempo: ${cronometro.elapsedMilliseconds} ms '
      '(${(cronometro.elapsedMicroseconds / resumo.jogos / 1000).toStringAsFixed(2)} ms por jogo)');
}

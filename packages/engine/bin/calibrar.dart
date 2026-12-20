import 'dart:io';

import 'package:engine/engine.dart';

/// Simula muitas partidas e mostra as estatísticas agregadas, para ajustar
/// os pesos do motor (classe Parametros).
///
/// Uso (dentro de packages/engine):
///   dart run bin/calibrar.dart                  10.000 jogos
///   dart run bin/calibrar.dart 2000             2.000 jogos
///   dart run bin/calibrar.dart 10000 jogos.csv  também grava cada jogo em CSV
void main(List<String> args) {
  final jogos = args.isNotEmpty ? int.parse(args[0]) : 10000;
  final csv = args.length > 1 ? File(args[1]).openWrite() : null;
  csv?.writeln('nivel_casa,nivel_fora,gols_casa,gols_fora');
  final cronometro = Stopwatch()..start();
  final resumo = calibrar(jogos: jogos, linhaCsv: csv?.writeln);
  csv?.close();
  stdout.writeln(resumo);
  stdout.writeln('Tempo: ${cronometro.elapsedMilliseconds} ms '
      '(${(cronometro.elapsedMicroseconds / jogos / 1000).toStringAsFixed(2)} ms por jogo)');
}

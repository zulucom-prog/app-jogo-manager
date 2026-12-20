import 'dart:io';

import 'package:engine/engine.dart';

/// Simula uma partida entre dois clubes fictícios e mostra os lances.
///
/// Uso (dentro de packages/engine):
///   dart run bin/simular.dart                 semente 1, clubes de nível 70 x 65
///   dart run bin/simular.dart 42 75 60        semente 42, nível 75 x 60
///   dart run bin/simular.dart 42 75 60 ofensivo:60
///        o mandante muda para estilo ofensivo aos 60 minutos
void main(List<String> args) {
  final semente = args.isNotEmpty ? int.parse(args[0]) : 1;
  final nivelCasa = args.length > 1 ? double.parse(args[1]) : 70.0;
  final nivelFora = args.length > 2 ? double.parse(args[2]) : 65.0;
  Estilo? novoEstilo;
  int? minutoMudanca;
  if (args.length > 3) {
    final partes = args[3].split(':');
    novoEstilo = Estilo.values.byName(partes[0]);
    minutoMudanca = int.parse(partes[1]);
  }

  final g = Gerador(semente);
  final casa = g.clube(nivelCasa);
  final fora = g.clube(nivelFora);
  final sim = SimulacaoPartida(
    mandante: casa,
    taticaMandante: escalarAutomaticamente(casa, Formacao.f442),
    visitante: fora,
    taticaVisitante: escalarAutomaticamente(fora, Formacao.f433),
    semente: semente,
  );

  String nome(Lado? l, String? id) {
    if (l == null || id == null) return '';
    final c = l == Lado.mandante ? casa : fora;
    return c.atleta(id).nome;
  }

  stdout.writeln(
      '${casa.nome} (nível $nivelCasa) x ${fora.nome} (nível $nivelFora)');
  stdout.writeln('Semente: $semente · Motor $versaoMotor\n');
  while (!sim.terminou) {
    if (novoEstilo != null && sim.minuto == minutoMudanca) {
      sim.intervir(Lado.mandante, MudancaTatica(estilo: novoEstilo));
      stdout.writeln("${sim.minuto.toString().padLeft(2)}' Mudança tática "
          '(${casa.nome}): ${sim.eventos.last.detalhe}');
    }
    for (final e in sim.proximoMinuto()) {
      final time = e.lado == null
          ? ''
          : (e.lado == Lado.mandante ? casa.nome : fora.nome);
      final texto = switch (e.tipo) {
        TipoEvento.gol =>
          'GOL! ${nome(e.lado, e.atletaId)} ($time) · ${e.placarMandante} x ${e.placarVisitante}',
        TipoEvento.finalizacao =>
          'Finalização de ${nome(e.lado, e.atletaId)} ($time)',
        TipoEvento.cartaoAmarelo =>
          'Amarelo para ${nome(e.lado, e.atletaId)} ($time)',
        TipoEvento.cartaoVermelho =>
          'VERMELHO para ${nome(e.lado, e.atletaId)} ($time)',
        TipoEvento.mudancaTatica => 'Mudança tática ($time): ${e.detalhe}',
        TipoEvento.intervalo =>
          '--- Intervalo: ${e.placarMandante} x ${e.placarVisitante} ---',
        TipoEvento.fim => '--- Fim de jogo ---',
        _ => null,
      };
      if (texto != null) {
        stdout.writeln("${e.minuto.toString().padLeft(2)}' $texto");
      }
    }
  }
  final m = sim.estatisticas(Lado.mandante);
  final v = sim.estatisticas(Lado.visitante);
  final posse = (100 * m.minutosDePosse / sim.duracao).round();
  stdout.writeln(
      '\nPlacar final: ${casa.nome} ${sim.golsMandante} x ${sim.golsVisitante} ${fora.nome}');
  stdout.writeln('Posse: $posse% x ${100 - posse}%');
  stdout.writeln('Finalizações: ${m.finalizacoes} x ${v.finalizacoes}');
  stdout.writeln('Faltas: ${m.faltas} x ${v.faltas}');
  stdout.writeln('Cartões amarelos: ${m.amarelos} x ${v.amarelos}');
}

/// Geração da tabela de jogos e das datas das rodadas.
library;

/// Um confronto de uma rodada.
class Confronto {
  const Confronto(this.rodada, this.mandante, this.visitante);
  final int rodada;
  final int mandante;
  final int visitante;

  @override
  String toString() => 'R$rodada: $mandante x $visitante';
}

/// Tabela de turno e returno pelo método do círculo.
///
/// Cada clube enfrenta todos os outros duas vezes, uma em casa e outra
/// fora; joga no máximo uma vez por rodada; e os mandos se alternam ao
/// longo do turno. Com número ímpar de clubes, um folga em cada rodada.
List<Confronto> turnoEReturno(List<int> clubes) {
  final times = List<int?>.of(clubes);
  if (times.length < 2) {
    throw ArgumentError('São necessários pelo menos 2 clubes');
  }
  if (times.length.isOdd) times.add(null); // folga
  final n = times.length;
  final turno = <Confronto>[];
  for (var r = 0; r < n - 1; r++) {
    for (var i = 0; i < n ~/ 2; i++) {
      final a = times[i];
      final b = times[n - 1 - i];
      if (a == null || b == null) continue;
      // Alterna o mando para equilibrar jogos em casa e fora.
      final inverter = (i == 0) ? r.isOdd : i.isOdd;
      turno.add(inverter ? Confronto(r + 1, b, a) : Confronto(r + 1, a, b));
    }
    // Gira todos menos o primeiro.
    times.insert(1, times.removeLast());
  }
  final rodadasTurno = n - 1;
  return [
    ...turno,
    for (final c in turno)
      Confronto(c.rodada + rodadasTurno, c.visitante, c.mandante),
  ];
}

/// Fuso fixo de Brasília (o Brasil não tem horário de verão desde 2019).
const deslocamentoBrasilia = Duration(hours: -3);

/// Datas (em UTC) de [quantidade] rodadas, a partir de [depoisDe], nos
/// [diasDaSemana] (1 = segunda ... 7 = domingo) e no [horario] "HH:MM" de
/// Brasília.
List<DateTime> datasDasRodadas({
  required int quantidade,
  required DateTime depoisDe,
  required List<int> diasDaSemana,
  required String horario,
}) {
  final partes = horario.split(':');
  final hora = int.parse(partes[0]);
  final minuto = int.parse(partes[1]);
  // Trabalha no "relógio de Brasília" e converte para UTC no fim.
  final agoraLocal = depoisDe.toUtc().add(deslocamentoBrasilia);
  var dia = DateTime.utc(agoraLocal.year, agoraLocal.month, agoraLocal.day);
  final datas = <DateTime>[];
  while (datas.length < quantidade) {
    if (diasDaSemana.contains(dia.weekday)) {
      final local = DateTime.utc(dia.year, dia.month, dia.day, hora, minuto);
      if (local.isAfter(agoraLocal)) {
        datas.add(local.subtract(deslocamentoBrasilia));
      }
    }
    dia = dia.add(const Duration(days: 1));
  }
  return datas;
}

/// Formata reais sem centavos: 20000000 -> "R$ 20.000.000".
String reais(num valor) {
  final s = valor.round().abs().toString();
  final partes = <String>[];
  for (var i = s.length; i > 0; i -= 3) {
    partes.insert(0, s.substring(i - 3 < 0 ? 0 : i - 3, i));
  }
  return '${valor < 0 ? '-' : ''}R\$ ${partes.join('.')}';
}

const nomesDias = {
  1: 'Seg',
  2: 'Ter',
  3: 'Qua',
  4: 'Qui',
  5: 'Sex',
  6: 'Sáb',
  7: 'Dom',
};

const nomesPosicoes = {
  'goleiro': 'GOL',
  'zagueiro': 'ZAG',
  'lateral': 'LAT',
  'volante': 'VOL',
  'meia': 'MEI',
  'atacante': 'ATA',
};

/// Data e hora no horário de Brasília (UTC−3, sem horário de verão):
/// "2026-12-23T00:00:00Z" -> "Ter 22/12 21:00".
String dataHoraBrasilia(String isoUtc) {
  final d = DateTime.parse(isoUtc).toUtc().subtract(const Duration(hours: 3));
  String dois(int n) => n.toString().padLeft(2, '0');
  return '${nomesDias[d.weekday]} ${dois(d.day)}/${dois(d.month)} '
      '${dois(d.hour)}:${dois(d.minute)}';
}

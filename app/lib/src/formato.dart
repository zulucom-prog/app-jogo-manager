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

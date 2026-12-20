import 'package:material_ui/material_ui.dart';

/// Tipos de lance mostrados nas listas (os demais, como falta e
/// finalização, só movem a bola no campo).
const descricoesLances = {
  'gol': 'Gol',
  'cartaoAmarelo': 'Cartão amarelo',
  'cartaoVermelho': 'Cartão vermelho',
  'substituicao': 'Substituição',
  'mudancaTatica': 'Mudança tática',
  'intervalo': 'Intervalo',
  'fim': 'Fim de jogo',
};

const iconesLances = {
  'gol': Icons.sports_soccer,
  'cartaoAmarelo': Icons.style,
  'cartaoVermelho': Icons.style,
  'substituicao': Icons.swap_horiz,
  'mudancaTatica': Icons.tune,
  'intervalo': Icons.pause,
  'fim': Icons.flag,
};

const nomesEstilos = {
  'defensivo': 'Defensivo',
  'equilibrado': 'Equilibrado',
  'ofensivo': 'Ofensivo',
};

/// Texto de um lance, por exemplo "Gol Joca Andrade (Vale Verde) · 1 x 0".
String descreverLance(
  Map<String, dynamic> e, {
  required String mandante,
  required String visitante,
  required Map<String, dynamic> nomes,
}) {
  final base = descricoesLances[e['tipo']] ?? e['tipo'] as String;
  final clube = switch (e['lado']) {
    'mandante' => mandante,
    'visitante' => visitante,
    _ => null,
  };
  String? nome(Object? id) => id == null ? null : nomes['$id'] as String?;
  final partes = <String>[base];
  if (e['tipo'] == 'substituicao') {
    partes.add(
      'sai ${nome(e['atletaId']) ?? '?'}, '
      'entra ${nome(e['atleta2Id']) ?? '?'}',
    );
  } else if (nome(e['atletaId']) case final n?) {
    partes.add(n);
  }
  if (clube != null) partes.add('($clube)');
  if (e['tipo'] == 'gol' || e['tipo'] == 'fim' || e['tipo'] == 'intervalo') {
    final placar = e['placar'] as List;
    partes.add('· ${placar[0]} x ${placar[1]}');
  }
  return partes.join(' ');
}

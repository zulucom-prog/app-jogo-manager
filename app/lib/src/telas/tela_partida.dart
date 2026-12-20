import 'package:material_ui/material_ui.dart';

import '../cliente_api.dart';
import '../formato.dart';
import 'comum.dart';

/// Resultado de uma partida com estatísticas e lances principais.
class TelaPartida extends StatelessWidget {
  const TelaPartida({super.key, required this.api, required this.partidaId});

  final ClienteApi api;
  final int partidaId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Partida')),
      body: Carregando<Map<String, dynamic>>(
        buscar: () => api.partida(partidaId),
        construir: (context, p, recarregar) {
          final encerrada = p['estado'] == 'encerrada';
          final nomes = (p['nomesAtletas'] as Map).cast<String, dynamic>();
          final eventos = (p['eventos'] as List)
              .cast<Map<String, dynamic>>()
              .where((e) => _descricoes.containsKey(e['tipo']))
              .toList();
          final est = p['estatisticas'] as Map<String, dynamic>?;
          final tema = Theme.of(context).textTheme;
          return RefreshIndicator(
            onRefresh: () async => recarregar(),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Rodada ${p['rodada']} · '
                  '${dataHoraBrasilia(p['agendadaPara'] as String)}',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        p['mandante'] as String,
                        textAlign: TextAlign.end,
                        style: tema.titleMedium,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        encerrada
                            ? '${p['golsMandante']} x ${p['golsVisitante']}'
                            : 'x',
                        key: const Key('placar'),
                        style: tema.headlineMedium,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        p['visitante'] as String,
                        style: tema.titleMedium,
                      ),
                    ),
                  ],
                ),
                if (!encerrada)
                  const Padding(
                    padding: EdgeInsets.only(top: 24),
                    child: Text(
                      'A partida ainda não foi disputada.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                if (est != null) ...[
                  const SizedBox(height: 16),
                  _Estatisticas(
                    mandante: (est['mandante'] as Map).cast<String, dynamic>(),
                    visitante: (est['visitante'] as Map)
                        .cast<String, dynamic>(),
                  ),
                ],
                if (eventos.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text('Lances', style: tema.titleMedium),
                  for (final e in eventos)
                    ListTile(
                      dense: true,
                      leading: Text("${e['minuto']}'"),
                      title: Text(_descrever(e, p, nomes)),
                      trailing: Icon(_icones[e['tipo']]),
                    ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

const _descricoes = {
  'gol': 'Gol',
  'cartaoAmarelo': 'Cartão amarelo',
  'cartaoVermelho': 'Cartão vermelho',
  'substituicao': 'Substituição',
  'mudancaTatica': 'Mudança tática',
  'intervalo': 'Intervalo',
  'fim': 'Fim de jogo',
};

const _icones = {
  'gol': Icons.sports_soccer,
  'cartaoAmarelo': Icons.style,
  'cartaoVermelho': Icons.style,
  'substituicao': Icons.swap_horiz,
  'mudancaTatica': Icons.tune,
  'intervalo': Icons.pause,
  'fim': Icons.flag,
};

String _descrever(
  Map<String, dynamic> e,
  Map<String, dynamic> p,
  Map<String, dynamic> nomes,
) {
  final base = _descricoes[e['tipo']]!;
  final clube = switch (e['lado']) {
    'mandante' => p['mandante'],
    'visitante' => p['visitante'],
    _ => null,
  };
  final atleta = nomes['${e['atletaId']}'] as String?;
  final partes = [
    base,
    ?atleta,
    if (clube != null) '($clube)',
  ];
  if (e['tipo'] == 'gol' || e['tipo'] == 'fim' || e['tipo'] == 'intervalo') {
    final placar = e['placar'] as List;
    partes.add('· ${placar[0]} x ${placar[1]}');
  }
  return partes.join(' ');
}

class _Estatisticas extends StatelessWidget {
  const _Estatisticas({required this.mandante, required this.visitante});

  final Map<String, dynamic> mandante;
  final Map<String, dynamic> visitante;

  static const _linhas = {
    'posse': 'Posse de bola (%)',
    'finalizacoes': 'Finalizações',
    'faltas': 'Faltas',
    'amarelos': 'Amarelos',
    'vermelhos': 'Vermelhos',
  };

  @override
  Widget build(BuildContext context) {
    final pm = (mandante['minutosDePosse'] as num?) ?? 0;
    final pv = (visitante['minutosDePosse'] as num?) ?? 0;
    final total = pm + pv;
    final m = {...mandante, if (total > 0) 'posse': (100 * pm / total).round()};
    final v = {
      ...visitante,
      if (total > 0) 'posse': 100 - (100 * pm / total).round(),
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            for (final MapEntry(:key, :value) in _linhas.entries)
              if (m[key] != null)
                Row(
                  children: [
                    SizedBox(width: 48, child: Text(_num(m[key]))),
                    Expanded(child: Text(value, textAlign: TextAlign.center)),
                    SizedBox(
                      width: 48,
                      child: Text(_num(v[key]), textAlign: TextAlign.end),
                    ),
                  ],
                ),
          ],
        ),
      ),
    );
  }

  static String _num(Object? v) =>
      v is double ? v.round().toString() : '${v ?? '-'}';
}

import 'package:material_ui/material_ui.dart';

import '../cliente_api.dart';
import '../formato.dart';
import 'comum.dart';
import 'tela_partida.dart';

/// Campeonato da liga: abas de classificação e jogos.
class TelaCampeonato extends StatelessWidget {
  const TelaCampeonato({
    super.key,
    required this.api,
    required this.ligaId,
    this.meuClubeId,
  });

  final ClienteApi api;
  final int ligaId;
  final int? meuClubeId;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Campeonato'),
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.leaderboard), text: 'Classificação'),
              Tab(icon: Icon(Icons.calendar_month), text: 'Jogos'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            ConteudoClassificacao(
              api: api,
              ligaId: ligaId,
              meuClubeId: meuClubeId,
            ),
            ConteudoCalendario(
              api: api,
              ligaId: ligaId,
              meuClubeId: meuClubeId,
            ),
          ],
        ),
      ),
    );
  }
}

/// Tabela de classificação. Puxe para baixo para atualizar.
class ConteudoClassificacao extends StatelessWidget {
  const ConteudoClassificacao({
    super.key,
    required this.api,
    required this.ligaId,
    this.meuClubeId,
  });

  final ClienteApi api;
  final int ligaId;
  final int? meuClubeId;

  @override
  Widget build(BuildContext context) {
    return Carregando<List<Map<String, dynamic>>>(
      buscar: () => api.classificacao(ligaId),
      construir: (context, linhas, recarregar) {
        if (linhas.isEmpty) {
          return const Center(child: Text('O campeonato ainda não começou.'));
        }
        final negrito = Theme.of(context).textTheme.bodyMedium
            ?.copyWith(fontWeight: FontWeight.bold);
        return RefreshIndicator(
          onRefresh: () async => recarregar(),
          child: ListView(
            padding: const EdgeInsets.all(8),
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  key: const Key('tabela-classificacao'),
                  columnSpacing: 14,
                  columns: const [
                    DataColumn(label: Text('#'), numeric: true),
                    DataColumn(label: Text('Clube')),
                    DataColumn(label: Text('P'), numeric: true),
                    DataColumn(label: Text('J'), numeric: true),
                    DataColumn(label: Text('V'), numeric: true),
                    DataColumn(label: Text('E'), numeric: true),
                    DataColumn(label: Text('D'), numeric: true),
                    DataColumn(label: Text('GP'), numeric: true),
                    DataColumn(label: Text('GC'), numeric: true),
                    DataColumn(label: Text('SG'), numeric: true),
                  ],
                  rows: [
                    for (final l in linhas)
                      DataRow(
                        selected: l['clubeId'] == meuClubeId,
                        cells: [
                          DataCell(Text('${l['posicao']}')),
                          DataCell(Text(l['clube'] as String)),
                          DataCell(Text('${l['pontos']}', style: negrito)),
                          DataCell(Text('${l['jogos']}')),
                          DataCell(Text('${l['vitorias']}')),
                          DataCell(Text('${l['empates']}')),
                          DataCell(Text('${l['derrotas']}')),
                          DataCell(Text('${l['golsPro']}')),
                          DataCell(Text('${l['golsContra']}')),
                          DataCell(Text('${l['saldo']}')),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Lista de jogos por rodada, com horário de Brasília e placar.
class ConteudoCalendario extends StatelessWidget {
  const ConteudoCalendario({
    super.key,
    required this.api,
    required this.ligaId,
    this.meuClubeId,
  });

  final ClienteApi api;
  final int ligaId;
  final int? meuClubeId;

  @override
  Widget build(BuildContext context) {
    return Carregando<Map<String, dynamic>>(
      buscar: () => api.calendario(ligaId),
      construir: (context, dados, recarregar) {
        final partidas = (dados['partidas'] as List)
            .cast<Map<String, dynamic>>();
        if (partidas.isEmpty) {
          return const Center(child: Text('O campeonato ainda não começou.'));
        }
        final itens = <Widget>[];
        int? rodada;
        for (final p in partidas) {
          if (p['rodada'] != rodada) {
            rodada = p['rodada'] as int;
            itens.add(
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Text(
                  'Rodada $rodada · ${dataHoraBrasilia(p['agendadaPara'] as String)}',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
            );
          }
          final encerrada = p['estado'] == 'encerrada';
          final meu =
              p['mandanteId'] == meuClubeId || p['visitanteId'] == meuClubeId;
          itens.add(
            ListTile(
              key: Key('partida-${p['id']}'),
              dense: true,
              leading: Icon(meu ? Icons.star : Icons.sports_soccer),
              title: Text(
                encerrada
                    ? '${p['mandante']} ${p['golsMandante']} x '
                          '${p['golsVisitante']} ${p['visitante']}'
                    : '${p['mandante']} x ${p['visitante']}',
              ),
              subtitle: Text(encerrada ? 'Encerrada' : 'Agendada'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      TelaPartida(api: api, partidaId: p['id'] as int),
                ),
              ),
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: () async => recarregar(),
          child: ListView(children: itens),
        );
      },
    );
  }
}

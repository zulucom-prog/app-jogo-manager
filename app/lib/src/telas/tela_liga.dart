import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../cliente_api.dart';
import '../formato.dart';
import 'comum.dart';
import 'tela_convite.dart';
import 'tela_elenco.dart';
import 'tela_meu_clube.dart';

/// Detalhes da liga: convite, configuração e clubes.
class TelaLiga extends StatelessWidget {
  const TelaLiga({super.key, required this.api, required this.ligaId});

  final ClienteApi api;
  final int ligaId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Liga')),
      body: Carregando<Map<String, dynamic>>(
        buscar: () => api.detalhesLiga(ligaId),
        construir: (context, liga, recarregar) {
          final config = liga['configuracao'] as Map<String, dynamic>;
          final clubes = (liga['clubes'] as List).cast<Map<String, dynamic>>();
          final meuClube = liga['meuClubeId'];
          final dias = (config['diasDaSemana'] as List)
              .map((d) => nomesDias[d])
              .join(', ');
          return RefreshIndicator(
            onRefresh: () async => recarregar(),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  liga['nome'] as String,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                Text('Organizada por ${liga['organizador']}'),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Convide seus amigos'),
                        const SizedBox(height: 4),
                        SelectableText(
                          liga['codigoConvite'] as String,
                          key: const Key('codigo-convite'),
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(letterSpacing: 4),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [
                            OutlinedButton.icon(
                              icon: const Icon(Icons.copy),
                              label: const Text('Copiar código'),
                              onPressed: () async {
                                await Clipboard.setData(
                                  ClipboardData(
                                    text: liga['codigoConvite'] as String,
                                  ),
                                );
                                if (context.mounted) {
                                  mostrarAviso(context, 'Código copiado');
                                }
                              },
                            ),
                            OutlinedButton.icon(
                              icon: const Icon(Icons.link),
                              label: const Text('Copiar link'),
                              onPressed: () async {
                                await Clipboard.setData(
                                  ClipboardData(
                                    text: liga['linkConvite'] as String,
                                  ),
                                );
                                if (context.mounted) {
                                  mostrarAviso(context, 'Link copiado');
                                }
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${clubes.length} clubes · jogos $dias às '
                  '${config['horario']} · saldo inicial '
                  '${reais(config['saldoInicial'] as num)}',
                ),
                Text(
                  config['completarComIa'] == true
                      ? 'Vagas sem gestor ficam com a IA'
                      : 'Só clubes com gestor humano disputam',
                ),
                if (meuClube != null) ...[
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    key: const Key('botao-meu-clube'),
                    icon: const Icon(Icons.shield),
                    label: const Text('Meu clube: tática e elenco'),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => TelaMeuClube(
                          api: api,
                          clubeId: meuClube as int,
                          nome:
                              clubes.firstWhere(
                                    (c) => c['id'] == meuClube,
                                  )['nome']
                                  as String,
                        ),
                      ),
                    ),
                  ),
                ],
                if (meuClube == null) ...[
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    key: const Key('botao-escolher-clube'),
                    icon: const Icon(Icons.shield),
                    label: const Text('Escolher meu clube'),
                    onPressed: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => TelaConvite(
                            api: api,
                            codigoInicial: liga['codigoConvite'] as String,
                          ),
                        ),
                      );
                      recarregar();
                    },
                  ),
                ],
                const SizedBox(height: 16),
                Text('Clubes', style: Theme.of(context).textTheme.titleMedium),
                for (final c in clubes)
                  ListTile(
                    leading: Icon(
                      c['id'] == meuClube
                          ? Icons.star
                          : (c['controlador'] == 'humano'
                                ? Icons.person
                                : Icons.smart_toy),
                    ),
                    title: Text(c['nome'] as String),
                    subtitle: Text(
                      c['controlador'] == 'humano'
                          ? 'Gestor: ${c['gestor']}'
                          : 'Administrado pela IA',
                    ),
                    trailing: Text((c['nivel'] as num).toStringAsFixed(1)),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => c['id'] == meuClube
                            ? TelaMeuClube(
                                api: api,
                                clubeId: c['id'] as int,
                                nome: c['nome'] as String,
                              )
                            : TelaElenco(api: api, clubeId: c['id'] as int),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

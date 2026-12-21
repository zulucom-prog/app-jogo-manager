import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../cliente_api.dart';
import '../config.dart';
import '../formato.dart';
import 'comum.dart';
import 'tela_campeonato.dart';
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
          final aguardando = liga['estado'] == 'aguardando';
          final livres = clubes.where((c) => c['livre'] == true).length;
          // Antes do início, convida para qualquer clube livre; depois, só
          // para os clubes que um gestor deixou.
          final convidar = aguardando || livres > 0;
          final link = linkConvite(liga['codigoConvite'] as String);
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
                if (liga['temporadaAtual'] != null)
                  Text('Temporada ${liga['temporadaAtual']}'),
                if (liga['aviso'] case final String aviso) ...[
                  const SizedBox(height: 12),
                  Card(
                    key: const Key('aviso-ia'),
                    color: Theme.of(context).colorScheme.secondaryContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.smart_toy),
                              const SizedBox(width: 8),
                              Expanded(child: Text(aviso)),
                            ],
                          ),
                          TextButton(
                            key: const Key('botao-entendi'),
                            onPressed: () async {
                              try {
                                await api.dispensarAviso(ligaId);
                                recarregar();
                              } catch (e) {
                                if (context.mounted) mostrarErro(context, e);
                              }
                            },
                            child: const Text('Entendi'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (!aguardando) ...[
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    key: const Key('botao-campeonato'),
                    icon: const Icon(Icons.emoji_events),
                    label: const Text('Campeonato: classificação e jogos'),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => TelaCampeonato(
                          api: api,
                          ligaId: ligaId,
                          meuClubeId: meuClube as int?,
                        ),
                      ),
                    ),
                  ),
                ],
                if (aguardando && liga['souOrganizador'] == true) ...[
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    key: const Key('botao-iniciar-liga'),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Iniciar liga'),
                    onPressed: () async {
                      final ok = await _iniciar(context);
                      if (ok) recarregar();
                    },
                  ),
                ],
                const SizedBox(height: 16),
                if (convidar)
                  Card(
                    key: const Key('cartao-convite'),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            aguardando
                                ? 'Convide seus amigos'
                                : livres == 1
                                ? 'Há 1 clube sem gestor. Convide alguém '
                                      'para assumir:'
                                : 'Há $livres clubes sem gestor. Convide '
                                      'alguém para assumir:',
                          ),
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
                              if (link != null)
                                OutlinedButton.icon(
                                  icon: const Icon(Icons.link),
                                  label: const Text('Copiar link'),
                                  onPressed: () async {
                                    await Clipboard.setData(
                                      ClipboardData(text: link),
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
                if (meuClube == null && convidar) ...[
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
                      c['controlador'] != 'humano'
                          ? 'Administrado pela IA'
                          : c['gestorAusente'] == true
                          ? 'Gestor: ${c['gestor']} · ausente, IA no comando'
                          : 'Gestor: ${c['gestor']}',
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
                if (meuClube != null) ...[
                  const SizedBox(height: 24),
                  OutlinedButton.icon(
                    key: const Key('botao-deixar-clube'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                    ),
                    icon: const Icon(Icons.logout),
                    label: const Text('Deixar o clube'),
                    onPressed: () async {
                      final saiu = await _deixarClube(context);
                      if (!saiu || !context.mounted) return;
                      if (liga['souOrganizador'] == true) {
                        recarregar();
                      } else {
                        Navigator.of(context).pop();
                      }
                    },
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  /// Confirma e deixa o clube. A IA assume e o clube fica livre no convite.
  Future<bool> _deixarClube(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Deixar o clube?'),
        content: const Text(
          'A IA passa a comandar o clube e ele fica livre para outra pessoa '
          'assumir pelo convite, com o elenco, o saldo e a campanha como '
          'estão. Você só volta se o clube (ou outro) estiver livre.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('botao-confirmar-saida'),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Deixar o clube'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return false;
    try {
      await api.sairDaLiga(ligaId);
      if (context.mounted) mostrarAviso(context, 'Você deixou o clube');
      return true;
    } catch (e) {
      if (context.mounted) mostrarErro(context, e);
      return false;
    }
  }

  /// Pergunta a confirmação (e o modo de teste) e inicia a liga.
  Future<bool> _iniciar(BuildContext context) async {
    final intervalo = await showDialog<int?>(
      context: context,
      builder: (_) => const _DialogoIniciar(),
    );
    if (intervalo == null || !context.mounted) return false;
    try {
      final r = await api.iniciarLiga(
        ligaId,
        intervaloMinutos: intervalo > 0 ? intervalo : null,
      );
      if (context.mounted) {
        mostrarAviso(
          context,
          'Liga iniciada: ${r['rodadas']} rodadas, primeira em '
          '${dataHoraBrasilia(r['primeiraRodada'] as String)}',
        );
      }
      return true;
    } catch (e) {
      if (context.mounted) mostrarErro(context, e);
      return false;
    }
  }
}

/// Confirmação do início. Devolve 0 (horário normal), os minutos do modo
/// de teste, ou null se cancelar.
class _DialogoIniciar extends StatefulWidget {
  const _DialogoIniciar();

  @override
  State<_DialogoIniciar> createState() => _DialogoIniciarState();
}

class _DialogoIniciarState extends State<_DialogoIniciar> {
  bool _teste = false;
  final _minutos = TextEditingController(text: '2');
  String? _erro;

  @override
  void dispose() {
    _minutos.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Iniciar liga?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Depois de iniciar, ninguém mais entra e o calendário é '
            'gerado. Os jogos acontecem sozinhos no horário marcado.',
          ),
          SwitchListTile(
            key: const Key('switch-modo-teste'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Modo de teste'),
            subtitle: const Text('Uma rodada a cada poucos minutos'),
            value: _teste,
            onChanged: (v) => setState(() => _teste = v),
          ),
          if (_teste)
            TextField(
              key: const Key('campo-intervalo'),
              controller: _minutos,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Minutos entre rodadas (1 a 1440)',
                errorText: _erro,
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('botao-confirmar-inicio'),
          onPressed: () {
            if (!_teste) return Navigator.of(context).pop(0);
            final n = int.tryParse(_minutos.text.trim());
            if (n == null || n < 1 || n > 1440) {
              setState(() => _erro = 'Informe de 1 a 1440');
              return;
            }
            Navigator.of(context).pop(n);
          },
          child: const Text('Iniciar'),
        ),
      ],
    );
  }
}

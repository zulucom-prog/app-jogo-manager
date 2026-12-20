import 'package:material_ui/material_ui.dart';

import '../cliente_api.dart';
import 'comum.dart';
import 'tela_convite.dart';
import 'tela_criar_liga.dart';
import 'tela_liga.dart';

/// "Minhas ligas": ponto de partida depois do login.
class TelaLigas extends StatelessWidget {
  const TelaLigas({super.key, required this.api, required this.aoSair});

  final ClienteApi api;
  final VoidCallback aoSair;

  @override
  Widget build(BuildContext context) {
    final chave = GlobalKey<State>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Minhas ligas'),
        actions: [
          IconButton(
            tooltip: 'Sair',
            icon: const Icon(Icons.logout),
            onPressed: aoSair,
          ),
        ],
      ),
      body: Carregando<List<Map<String, dynamic>>>(
        key: chave,
        buscar: api.minhasLigas,
        construir: (context, ligas, recarregar) {
          Future<void> abrir(Widget tela) async {
            await Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => tela));
            recarregar();
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('botao-criar-liga'),
                      icon: const Icon(Icons.add),
                      label: const Text('Criar liga'),
                      onPressed: () => abrir(TelaCriarLiga(api: api)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('botao-entrar-convite'),
                      icon: const Icon(Icons.vpn_key),
                      label: const Text('Entrar por convite'),
                      onPressed: () => abrir(TelaConvite(api: api)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (ligas.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Text(
                    'Você ainda não participa de nenhuma liga. Crie uma ou '
                    'entre com o código que um amigo enviou.',
                    textAlign: TextAlign.center,
                  ),
                ),
              for (final l in ligas)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.emoji_events),
                    title: Text(l['nome'] as String),
                    subtitle: Text(
                      l['clubeNome'] != null
                          ? 'Seu clube: ${l['clubeNome']}'
                          : 'Você ainda não escolheu um clube',
                    ),
                    trailing: l['organizador'] == true
                        ? const Chip(label: Text('Organizador'))
                        : null,
                    onTap: () =>
                        abrir(TelaLiga(api: api, ligaId: l['id'] as int)),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

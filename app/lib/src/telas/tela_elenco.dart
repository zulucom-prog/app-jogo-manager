import 'package:material_ui/material_ui.dart';

import '../cliente_api.dart';
import '../formato.dart';
import 'comum.dart';

/// Elenco de um clube (somente leitura).
class TelaElenco extends StatelessWidget {
  const TelaElenco({super.key, required this.api, required this.clubeId});

  final ClienteApi api;
  final int clubeId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Elenco')),
      body: ConteudoElenco(api: api, clubeId: clubeId),
    );
  }
}

/// Lista do elenco, usada na tela de elenco e na aba do Meu clube.
class ConteudoElenco extends StatelessWidget {
  const ConteudoElenco({super.key, required this.api, required this.clubeId});

  final ClienteApi api;
  final int clubeId;

  static const _ordem = [
    'goleiro',
    'zagueiro',
    'lateral',
    'volante',
    'meia',
    'atacante',
  ];

  @override
  Widget build(BuildContext context) {
    return Carregando<Map<String, dynamic>>(
      buscar: () => api.elenco(clubeId),
      construir: (context, clube, _) {
        final atletas = (clube['atletas'] as List).cast<Map<String, dynamic>>()
          ..sort((a, b) {
            final p = _ordem
                .indexOf(a['posicao'] as String)
                .compareTo(_ordem.indexOf(b['posicao'] as String));
            return p != 0 ? p : (b['geral'] as int) - (a['geral'] as int);
          });
        return ListView(
          children: [
            ListTile(
              title: Text(
                clube['nome'] as String,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              subtitle: Text('Saldo: ${reais(clube['saldo'] as num)}'),
            ),
            const Divider(),
            for (final a in atletas)
              ListTile(
                dense: true,
                leading: CircleAvatar(
                  child: Text(
                    nomesPosicoes[a['posicao']] ?? '?',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
                title: Text(a['nome'] as String),
                subtitle: Text('${a['idade']} anos'),
                trailing: Text(
                  '${a['geral']}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
          ],
        );
      },
    );
  }
}

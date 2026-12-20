import 'package:material_ui/material_ui.dart';

import '../cliente_api.dart';
import 'tela_elenco.dart';
import 'tela_tatica.dart';

/// Meu clube: abas de tática e elenco.
class TelaMeuClube extends StatelessWidget {
  const TelaMeuClube({
    super.key,
    required this.api,
    required this.clubeId,
    required this.nome,
  });

  final ClienteApi api;
  final int clubeId;
  final String nome;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(nome),
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.sports), text: 'Tática'),
              Tab(icon: Icon(Icons.groups), text: 'Elenco'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            EditorTatica(api: api, clubeId: clubeId),
            ConteudoElenco(api: api, clubeId: clubeId),
          ],
        ),
      ),
    );
  }
}

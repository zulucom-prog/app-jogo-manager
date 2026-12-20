import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import 'src/cliente_api.dart';
import 'src/config.dart';

void main() {
  runApp(AppFutebol(api: ClienteApi(enderecoApi())));
}

/// Raiz do aplicativo.
///
/// Etapa 0: uma única tela que mostra se o app consegue falar com o
/// servidor. As telas de cadastro e ligas chegam na etapa 2.
class AppFutebol extends StatelessWidget {
  const AppFutebol({super.key, required this.api});

  final ClienteApi api;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Gestor de Futebol',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1B7F3B)),
        useMaterial3: true,
      ),
      home: TelaStatus(api: api),
    );
  }
}

class TelaStatus extends StatefulWidget {
  const TelaStatus({super.key, required this.api});

  final ClienteApi api;

  @override
  State<TelaStatus> createState() => _TelaStatusState();
}

class _TelaStatusState extends State<TelaStatus> {
  late Future<Saude> _saude;

  @override
  void initState() {
    super.initState();
    _saude = widget.api.verificarSaude();
  }

  void _verificarDeNovo() {
    setState(() => _saude = widget.api.verificarSaude());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Gestor de Futebol')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: FutureBuilder<Saude>(
            future: _saude,
            builder: (context, snap) {
              if (!snap.hasData) {
                return const CircularProgressIndicator();
              }
              final s = snap.data!;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    s.ok ? Icons.check_circle : Icons.error,
                    size: 72,
                    color: s.ok ? Colors.green : Colors.red,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    s.mensagem,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text('Servidor: ${widget.api.endereco}'),
                  Text('Motor no servidor: ${s.versaoMotor ?? '-'}'),
                  const Text('Motor no app: $versaoMotor'),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: _verificarDeNovo,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Verificar de novo'),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

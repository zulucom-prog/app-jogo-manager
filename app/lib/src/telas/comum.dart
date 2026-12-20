import 'package:material_ui/material_ui.dart';

import '../cliente_api.dart';

/// Mostra a mensagem de um erro numa barra inferior.
void mostrarErro(BuildContext context, Object erro) {
  final msg = erro is ErroApi ? erro.mensagem : 'Algo deu errado: $erro';
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

/// Mostra um texto curto de confirmação.
void mostrarAviso(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

/// Conteúdo carregado da API com estados de espera, erro e tentar de novo.
class Carregando<T> extends StatefulWidget {
  const Carregando({super.key, required this.buscar, required this.construir});

  final Future<T> Function() buscar;
  final Widget Function(BuildContext context, T dados, VoidCallback recarregar)
  construir;

  @override
  State<Carregando<T>> createState() => _CarregandoState<T>();
}

class _CarregandoState<T> extends State<Carregando<T>> {
  late Future<T> _futuro;

  @override
  void initState() {
    super.initState();
    _futuro = widget.buscar();
  }

  void _recarregar() {
    final novo = widget.buscar();
    setState(() {
      _futuro = novo;
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: _futuro,
      builder: (context, snap) {
        if (snap.hasError) {
          final e = snap.error;
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    e is ErroApi ? e.mensagem : '$e',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: _recarregar,
                    child: const Text('Tentar de novo'),
                  ),
                ],
              ),
            ),
          );
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        return widget.construir(context, snap.data as T, _recarregar);
      },
    );
  }
}

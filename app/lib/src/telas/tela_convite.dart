import 'package:material_ui/material_ui.dart';

import '../cliente_api.dart';
import 'comum.dart';
import 'tela_liga.dart';

/// Entrar numa liga pelo código: digita o código, vê os clubes livres e
/// escolhe um.
class TelaConvite extends StatefulWidget {
  const TelaConvite({super.key, required this.api, this.codigoInicial});

  final ClienteApi api;
  final String? codigoInicial;

  @override
  State<TelaConvite> createState() => _TelaConviteState();
}

class _TelaConviteState extends State<TelaConvite> {
  late final _codigo = TextEditingController(text: widget.codigoInicial);
  Map<String, dynamic>? _previa;
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    if ((widget.codigoInicial ?? '').isNotEmpty) _buscar();
  }

  @override
  void dispose() {
    _codigo.dispose();
    super.dispose();
  }

  Future<void> _buscar() async {
    setState(() => _ocupado = true);
    try {
      final p = await widget.api.previaConvite(_codigo.text);
      setState(() => _previa = p);
    } catch (e) {
      if (mounted) mostrarErro(context, e);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _escolher(Map<String, dynamic> clube) async {
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Assumir ${clube['nome']}?'),
        content: Text(
          _previa?['estado'] == 'em_andamento'
              ? 'Você recebe o clube como ele está agora: elenco, saldo, '
                    'tática e pontos na tabela. Se um dia sair, a IA assume '
                    'e o clube fica livre para outra pessoa.'
              : 'Você será o gestor deste clube nesta liga. Se um dia sair, '
                    'a IA assume e o clube fica livre para outra pessoa.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Assumir'),
          ),
        ],
      ),
    );
    if (confirmado != true) return;
    setState(() => _ocupado = true);
    try {
      final r = await widget.api.assumirClube(_codigo.text, clube['id'] as int);
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => TelaLiga(api: widget.api, ligaId: r['ligaId'] as int),
        ),
      );
    } catch (e) {
      if (mounted) {
        mostrarErro(context, e);
        await _buscar(); // atualiza a lista de clubes livres
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final previa = _previa;
    final clubes = (previa?['clubes'] as List?)?.cast<Map<String, dynamic>>();
    return Scaffold(
      appBar: AppBar(title: const Text('Entrar por convite')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('campo-codigo'),
                  controller: _codigo,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Código do convite',
                  ),
                  onSubmitted: (_) => _buscar(),
                ),
              ),
              const SizedBox(width: 12),
              FilledButton(
                key: const Key('botao-buscar-convite'),
                onPressed: _ocupado ? null : _buscar,
                child: const Text('Buscar'),
              ),
            ],
          ),
          if (previa != null) ...[
            const SizedBox(height: 24),
            Text(
              previa['nome'] as String,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text('Organizada por ${previa['organizador']}'),
            const SizedBox(height: 16),
            Text(
              previa['estado'] == 'em_andamento'
                  ? 'A liga já começou. Você pode assumir um clube que o '
                        'gestor deixou:'
                  : 'Escolha um clube livre:',
            ),
            for (final c in clubes!)
              ListTile(
                title: Text(c['nome'] as String),
                subtitle: Text(
                  c['livre'] == true
                      ? 'Nível ${(c['nivel'] as num).toStringAsFixed(1)} · livre'
                      : c['gestor'] == null
                      ? 'Administrado pela IA'
                      : 'Gestor: ${c['gestor']}',
                ),
                enabled: c['livre'] == true && !_ocupado,
                trailing: c['livre'] == true
                    ? const Icon(Icons.chevron_right)
                    : Icon(
                        c['gestor'] == null ? Icons.smart_toy : Icons.person,
                      ),
                onTap: () => _escolher(c),
              ),
          ],
        ],
      ),
    );
  }
}

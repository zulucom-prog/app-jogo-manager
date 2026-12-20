import 'package:material_ui/material_ui.dart';

import '../cliente_api.dart';
import '../formato.dart';
import 'comum.dart';
import 'tela_liga.dart';

/// Formulário de criação de liga privada.
class TelaCriarLiga extends StatefulWidget {
  const TelaCriarLiga({super.key, required this.api});

  final ClienteApi api;

  @override
  State<TelaCriarLiga> createState() => _TelaCriarLigaState();
}

class _TelaCriarLigaState extends State<TelaCriarLiga> {
  final _form = GlobalKey<FormState>();
  final _nome = TextEditingController();
  double _clubes = 10;
  bool _completarComIa = true;
  double _saldoMilhoes = 20;
  final Set<int> _dias = {3, 7};
  TimeOfDay _horario = const TimeOfDay(hour: 21, minute: 0);
  double _duracao = 5;
  bool _enviando = false;

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  String get _horarioTexto =>
      '${_horario.hour.toString().padLeft(2, '0')}:${_horario.minute.toString().padLeft(2, '0')}';

  Future<void> _criar() async {
    if (!_form.currentState!.validate()) return;
    if (_dias.isEmpty) {
      mostrarAviso(context, 'Escolha pelo menos um dia de jogo');
      return;
    }
    setState(() => _enviando = true);
    try {
      final liga = await widget.api.criarLiga(
        nome: _nome.text.trim(),
        quantidadeClubes: _clubes.round(),
        completarComIa: _completarComIa,
        saldoInicial: (_saldoMilhoes * 1000000).round(),
        diasDaSemana: _dias.toList()..sort(),
        horario: _horarioTexto,
        duracaoPartidaMinutos: _duracao.round(),
      );
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => TelaLiga(api: widget.api, ligaId: liga['id'] as int),
        ),
      );
    } catch (e) {
      if (mounted) mostrarErro(context, e);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Criar liga')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              key: const Key('campo-nome-liga'),
              controller: _nome,
              decoration: const InputDecoration(labelText: 'Nome da liga'),
              validator: (v) =>
                  (v ?? '').trim().length < 3 ? 'Mínimo de 3 caracteres' : null,
            ),
            const SizedBox(height: 16),
            Text('Clubes na liga: ${_clubes.round()}'),
            Slider(
              value: _clubes,
              min: 4,
              max: 20,
              divisions: 16,
              label: '${_clubes.round()}',
              onChanged: (v) => setState(() => _clubes = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Completar vagas com clubes da IA'),
              subtitle: Text(
                _completarComIa
                    ? 'Clubes sem gestor humano são administrados pela IA'
                    : 'A liga terá só os clubes escolhidos por humanos',
              ),
              value: _completarComIa,
              onChanged: (v) => setState(() => _completarComIa = v),
            ),
            const SizedBox(height: 8),
            Text(
              'Saldo inicial de cada clube: '
              '${reais(_saldoMilhoes * 1000000)}',
            ),
            Slider(
              value: _saldoMilhoes,
              min: 1,
              max: 100,
              divisions: 99,
              onChanged: (v) => setState(() => _saldoMilhoes = v),
            ),
            const SizedBox(height: 8),
            const Text('Dias de jogo'),
            Wrap(
              spacing: 6,
              children: [
                for (final d in nomesDias.entries)
                  FilterChip(
                    label: Text(d.value),
                    selected: _dias.contains(d.key),
                    onSelected: (s) => setState(
                      () => s ? _dias.add(d.key) : _dias.remove(d.key),
                    ),
                  ),
              ],
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Horário das partidas'),
              subtitle: const Text('Horário de Brasília'),
              trailing: Text(
                _horarioTexto,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              onTap: () async {
                final h = await showTimePicker(
                  context: context,
                  initialTime: _horario,
                );
                if (h != null) setState(() => _horario = h);
              },
            ),
            Text('Duração de cada partida ao vivo: ${_duracao.round()} min'),
            Slider(
              key: const Key('slider-duracao'),
              value: _duracao,
              min: 3,
              max: 20,
              divisions: 17,
              label: '${_duracao.round()} min',
              onChanged: (v) => setState(() => _duracao = v),
            ),
            const SizedBox(height: 24),
            FilledButton(
              key: const Key('botao-confirmar-liga'),
              onPressed: _enviando ? null : _criar,
              child: const Text('Criar liga'),
            ),
          ],
        ),
      ),
    );
  }
}

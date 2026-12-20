import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../cliente_api.dart';
import 'comum.dart';

const _nomesEstilo = {
  Estilo.defensivo: 'Defensivo',
  Estilo.equilibrado: 'Equilibrado',
  Estilo.ofensivo: 'Ofensivo',
};

/// Editor de tática: formação, estilo, pressão e escalação no campo.
class EditorTatica extends StatefulWidget {
  const EditorTatica({super.key, required this.api, required this.clubeId});

  final ClienteApi api;
  final int clubeId;

  @override
  State<EditorTatica> createState() => _EditorTaticaState();
}

class _EditorTaticaState extends State<EditorTatica> {
  bool _carregando = true;
  Object? _erro;
  late Clube _clube;
  late Formacao _formacao;
  late List<String> _titulares;
  late Estilo _estilo;
  late double _pressao;
  String? _origem; // texto sobre quem salvou a tática vigente
  bool _alterada = false;
  bool _salvando = false;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final r = await Future.wait([
        widget.api.elenco(widget.clubeId),
        widget.api.tatica(widget.clubeId),
      ]);
      final elenco = r[0];
      final t = r[1];
      _clube = Clube(
        id: '${widget.clubeId}',
        nome: elenco['nome'] as String,
        elenco: [
          for (final a in elenco['atletas'] as List)
            Atleta.fromJson(Map<String, dynamic>.from(a as Map)),
        ],
      );
      final tatica = Tatica.fromJson(t);
      _formacao = tatica.formacao;
      _titulares = List.of(tatica.titulares);
      _estilo = tatica.estilo;
      _pressao = tatica.pressao;
      _origem = t['sugerida'] == true
          ? 'Sugestão automática (ainda não salva)'
          : (t['autor'] == 'ia'
                ? 'Tática deixada pela IA'
                : 'Tática salva por você');
      _alterada = false;
    } catch (e) {
      _erro = e;
    }
    if (mounted) setState(() => _carregando = false);
  }

  Atleta _atleta(String id) => _clube.atleta(id);

  double _nota(Atleta a, Posicao p) => a.notaNaPosicao(p) * a.adequacao(p);

  void _marcarAlterada(VoidCallback mudanca) {
    setState(() {
      mudanca();
      _alterada = true;
    });
  }

  void _escalarAutomaticamente() {
    final t = escalarAutomaticamente(
      _clube,
      _formacao,
      estilo: _estilo,
      pressao: _pressao,
    );
    _marcarAlterada(() => _titulares = List.of(t.titulares));
  }

  Future<void> _escolherPara(int vaga) async {
    final pos = _formacao.posicoes[vaga];
    final opcoes = List.of(_clube.elenco)
      ..sort((a, b) => _nota(b, pos).compareTo(_nota(a, pos)));
    final escolhido = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => ListView(
        children: [
          ListTile(
            title: Text(
              'Escolher ${pos.sigla}',
              style: Theme.of(ctx).textTheme.titleMedium,
            ),
          ),
          for (final a in opcoes)
            ListTile(
              key: Key('opcao-${a.id}'),
              leading: CircleAvatar(
                child: Text(
                  a.posicao.sigla,
                  style: const TextStyle(fontSize: 11),
                ),
              ),
              title: Text(a.nome),
              subtitle: Text(
                _titulares.contains(a.id)
                    ? 'Titular (${_formacao.posicoes[_titulares.indexOf(a.id)].sigla})'
                    : 'Reserva',
              ),
              trailing: Text(
                _nota(a, pos).round().toString(),
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
              onTap: () => Navigator.pop(ctx, a.id),
            ),
        ],
      ),
    );
    if (escolhido == null || escolhido == _titulares[vaga]) return;
    _marcarAlterada(() {
      final outraVaga = _titulares.indexOf(escolhido);
      if (outraVaga >= 0) {
        // Já era titular: troca as duas vagas de lugar.
        _titulares[outraVaga] = _titulares[vaga];
      }
      _titulares[vaga] = escolhido;
    });
  }

  Future<void> _salvar() async {
    setState(() => _salvando = true);
    try {
      await widget.api.salvarTatica(widget.clubeId, {
        'formacao': _formacao.name,
        'titulares': _titulares,
        'estilo': _estilo.name,
        'pressao': double.parse(_pressao.toStringAsFixed(2)),
      });
      if (!mounted) return;
      mostrarAviso(context, 'Tática salva');
      setState(() {
        _alterada = false;
        _origem = 'Tática salva por você';
      });
    } catch (e) {
      if (mounted) mostrarErro(context, e);
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  /// Média das notas efetivas dos titulares de um setor (0 a 100).
  int _forcaSetor(Setor s) {
    var soma = 0.0, n = 0;
    for (var i = 0; i < 11; i++) {
      final pos = _formacao.posicoes[i];
      if (pos.setor != s) continue;
      soma += _nota(_atleta(_titulares[i]), pos);
      n++;
    }
    return n == 0 ? 0 : (soma / n).round();
  }

  @override
  Widget build(BuildContext context) {
    if (_carregando) return const Center(child: CircularProgressIndicator());
    if (_erro != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('$_erro'),
            OutlinedButton(
              onPressed: _carregar,
              child: const Text('Tentar de novo'),
            ),
          ],
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(_origem ?? '', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        Row(
          children: [
            const Text('Formação: '),
            DropdownButton<Formacao>(
              key: const Key('seletor-formacao'),
              value: _formacao,
              items: [
                for (final f in Formacao.values)
                  DropdownMenuItem(value: f, child: Text(f.nome)),
              ],
              onChanged: (f) {
                if (f != null) _marcarAlterada(() => _formacao = f);
              },
            ),
            const Spacer(),
            TextButton.icon(
              key: const Key('botao-automatica'),
              icon: const Icon(Icons.auto_fix_high),
              label: const Text('Automática'),
              onPressed: _escalarAutomaticamente,
            ),
          ],
        ),
        SegmentedButton<Estilo>(
          segments: [
            for (final e in Estilo.values)
              ButtonSegment(value: e, label: Text(_nomesEstilo[e]!)),
          ],
          selected: {_estilo},
          onSelectionChanged: (s) => _marcarAlterada(() => _estilo = s.first),
        ),
        const SizedBox(height: 8),
        Text(
          'Pressão: ${(_pressao * 100).round()}% '
          '${_pressao > 0.7 ? '(cansa mais)' : ''}',
        ),
        Slider(
          value: _pressao,
          divisions: 10,
          onChanged: (v) => _marcarAlterada(() => _pressao = v),
        ),
        Text(
          'Força: defesa ${_forcaSetor(Setor.defesa)} · '
          'meio ${_forcaSetor(Setor.meio)} · '
          'ataque ${_forcaSetor(Setor.ataque)} · '
          'goleiro ${_forcaSetor(Setor.goleiro)}',
        ),
        const SizedBox(height: 12),
        _Campo(
          formacao: _formacao,
          titulares: _titulares,
          atleta: _atleta,
          nota: _nota,
          aoTocar: _escolherPara,
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          key: const Key('botao-salvar-tatica'),
          icon: const Icon(Icons.save),
          label: Text(_alterada ? 'Salvar tática' : 'Tática salva'),
          onPressed: _alterada && !_salvando ? _salvar : null,
        ),
        const SizedBox(height: 8),
        Text(
          'Se você não estiver presente na hora do jogo, vale a última '
          'tática salva.',
          style: Theme.of(context).textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

/// Campo visto de cima com os 11 titulares nas posições da formação.
class _Campo extends StatelessWidget {
  const _Campo({
    required this.formacao,
    required this.titulares,
    required this.atleta,
    required this.nota,
    required this.aoTocar,
  });

  final Formacao formacao;
  final List<String> titulares;
  final Atleta Function(String id) atleta;
  final double Function(Atleta a, Posicao p) nota;
  final void Function(int vaga) aoTocar;

  static const _alturaSetor = {
    Setor.goleiro: 0.9,
    Setor.defesa: 0.7,
    Setor.meio: 0.45,
    Setor.ataque: 0.17,
  };

  /// Posição (x, y) de cada vaga, de 0 a 1.
  List<Offset> _posicoes() {
    final resultado = List<Offset>.filled(11, Offset.zero);
    for (final s in Setor.values) {
      final vagas = [
        for (var i = 0; i < 11; i++)
          if (formacao.posicoes[i].setor == s) i,
      ];
      for (var k = 0; k < vagas.length; k++) {
        final x = (k + 1) / (vagas.length + 1);
        resultado[vagas[k]] = Offset(x, _alturaSetor[s]!);
      }
    }
    return resultado;
  }

  @override
  Widget build(BuildContext context) {
    final pos = _posicoes();
    return AspectRatio(
      aspectRatio: 0.72,
      child: LayoutBuilder(
        builder: (context, c) {
          return Container(
            decoration: BoxDecoration(
              color: const Color(0xFF2E7D32),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white70, width: 2),
            ),
            child: Stack(
              children: [
                // Linha do meio-campo e grande área, só para orientar.
                Positioned(
                  left: 0,
                  right: 0,
                  top: c.maxHeight / 2,
                  child: Container(height: 2, color: Colors.white54),
                ),
                Positioned(
                  left: c.maxWidth * 0.25,
                  right: c.maxWidth * 0.25,
                  bottom: 0,
                  height: c.maxHeight * 0.14,
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white54, width: 2),
                    ),
                  ),
                ),
                for (var i = 0; i < 11; i++)
                  Positioned(
                    left: pos[i].dx * c.maxWidth - 40,
                    top: pos[i].dy * c.maxHeight - 26,
                    width: 80,
                    child: _Jogador(
                      key: Key('vaga-$i'),
                      sigla: formacao.posicoes[i].sigla,
                      atleta: atleta(titulares[i]),
                      nota: nota(
                        atleta(titulares[i]),
                        formacao.posicoes[i],
                      ).round(),
                      foraDePosicao:
                          atleta(titulares[i]).adequacao(formacao.posicoes[i]) <
                          0.9,
                      aoTocar: () => aoTocar(i),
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

class _Jogador extends StatelessWidget {
  const _Jogador({
    super.key,
    required this.sigla,
    required this.atleta,
    required this.nota,
    required this.foraDePosicao,
    required this.aoTocar,
  });

  final String sigla;
  final Atleta atleta;
  final int nota;
  final bool foraDePosicao;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final sobrenome = atleta.nome.split(' ').last;
    return GestureDetector(
      onTap: aoTocar,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: foraDePosicao ? Colors.orange : Colors.white,
            child: Text(
              '$nota',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.black,
              ),
            ),
          ),
          Text(
            sobrenome,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 11),
          ),
          Text(
            sigla,
            style: const TextStyle(color: Colors.white70, fontSize: 10),
          ),
        ],
      ),
    );
  }
}

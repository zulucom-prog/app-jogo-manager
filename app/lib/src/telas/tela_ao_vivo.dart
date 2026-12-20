import 'dart:async';
import 'dart:convert';

import 'package:engine/engine.dart' show Formacao, Posicao, Setor;
import 'package:material_ui/material_ui.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../cliente_api.dart';
import '../formato.dart';
import '../lances.dart';
import 'comum.dart';

/// Fonte das mensagens da partida (os testes trocam por uma falsa).
typedef FonteAoVivo = Stream<Map<String, dynamic>> Function();

/// Recebe a partida pelo WebSocket. Se a conexão não abrir ou cair antes do
/// fim, continua consultando o servidor a cada segundo.
Stream<Map<String, dynamic>> transmissaoAoVivo(
  ClienteApi api,
  int partidaId,
) async* {
  var desde = 0;
  try {
    final canal = WebSocketChannel.connect(api.enderecoAoVivo(partidaId));
    await canal.ready;
    await for (final m in canal.stream) {
      final dados = jsonDecode(m as String) as Map<String, dynamic>;
      if (dados['erro'] != null) break;
      desde = dados['proximaSequencia'] as int;
      yield dados;
      if (dados['estado'] == 'encerrada') return;
    }
  } catch (_) {
    // segue para a consulta periódica
  }
  while (true) {
    Map<String, dynamic> dados;
    try {
      dados = await api.aoVivo(partidaId, desde: desde);
    } on ErroApi catch (e) {
      if (e.status == 0) {
        await Future<void>.delayed(const Duration(seconds: 2));
        continue;
      }
      rethrow;
    }
    desde = dados['proximaSequencia'] as int;
    yield dados;
    if (dados['estado'] == 'encerrada') return;
    await Future<void>.delayed(const Duration(seconds: 1));
  }
}

/// Partida ao vivo: placar, relógio, campo 2D, lances e, para o gestor de
/// um dos clubes, o painel para mexer no time.
class TelaAoVivo extends StatefulWidget {
  const TelaAoVivo({
    super.key,
    required this.api,
    required this.partidaId,
    this.fonte,
  });

  final ClienteApi api;
  final int partidaId;
  final FonteAoVivo? fonte;

  @override
  State<TelaAoVivo> createState() => _TelaAoVivoState();
}

class _TelaAoVivoState extends State<TelaAoVivo> {
  StreamSubscription<Map<String, dynamic>>? _assinatura;
  Map<String, dynamic>? _atual;
  final _eventos = <Map<String, dynamic>>[];
  final _sequencias = <int>{};
  Map<String, dynamic> _nomes = {};
  Map<String, dynamic> _posicoes = {};
  final _estadoPedidos = <int, String>{};
  Object? _erro;

  @override
  void initState() {
    super.initState();
    final fonte =
        widget.fonte ?? () => transmissaoAoVivo(widget.api, widget.partidaId);
    _assinatura = fonte().listen(
      _receber,
      onError: (Object e) => setState(() => _erro = e),
    );
  }

  @override
  void dispose() {
    _assinatura?.cancel();
    super.dispose();
  }

  void _receber(Map<String, dynamic> m) {
    final avisos = <String>[];
    for (final p in (m['meusPedidos'] as List? ?? const [])) {
      final id = p['id'] as int;
      final antes = _estadoPedidos[id];
      final agora = p['estado'] as String;
      if (antes == 'pendente' && agora == 'recusada') {
        avisos.add('Pedido recusado: ${p['motivo']}');
      } else if (antes == 'pendente' && agora == 'aplicada') {
        avisos.add('Mudança feita no minuto ${p['minutoAplicada']}');
      }
      _estadoPedidos[id] = agora;
    }
    setState(() {
      _atual = m;
      _erro = null;
      if (m['nomesAtletas'] case final Map<String, dynamic> n) _nomes = n;
      if (m['posicoesAtletas'] case final Map<String, dynamic> p) {
        _posicoes = p;
      }
      for (final e in (m['eventos'] as List).cast<Map<String, dynamic>>()) {
        if (_sequencias.add(e['sequencia'] as int)) _eventos.add(e);
      }
    });
    if (avisos.isNotEmpty && mounted) mostrarAviso(context, avisos.join('\n'));
  }

  Future<void> _abrirPainel() async {
    final atual = _atual!;
    final lado = atual['meuLado'] as String;
    final situacao = (atual['situacao'] as Map)[lado] as Map<String, dynamic>;
    final pedido = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => PainelIntervencao(
        situacao: situacao,
        nomes: _nomes,
        posicoes: _posicoes,
      ),
    );
    if (pedido == null || !mounted) return;
    try {
      final r = await widget.api.intervir(widget.partidaId, pedido);
      _estadoPedidos[r['id'] as int] = 'pendente';
      if (mounted) {
        mostrarAviso(
          context,
          'Pedido enviado: vale a partir do próximo minuto',
        );
      }
    } catch (e) {
      if (mounted) mostrarErro(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _atual;
    final aoVivo = p?['estado'] == 'ao_vivo';
    return Scaffold(
      appBar: AppBar(title: Text(aoVivo ? 'Ao vivo' : 'Partida')),
      floatingActionButton: aoVivo && p?['meuLado'] != null
          ? FloatingActionButton.extended(
              key: const Key('botao-mexer-no-time'),
              icon: const Icon(Icons.swap_horiz),
              label: const Text('Mexer no time'),
              onPressed: _abrirPainel,
            )
          : null,
      body: p == null
          ? Center(
              child: _erro == null
                  ? const CircularProgressIndicator()
                  : Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _erro is ErroApi
                            ? (_erro as ErroApi).mensagem
                            : 'Não foi possível acompanhar a partida',
                        textAlign: TextAlign.center,
                      ),
                    ),
            )
          : _conteudo(context, p),
    );
  }

  Widget _conteudo(BuildContext context, Map<String, dynamic> p) {
    final tema = Theme.of(context).textTheme;
    final situacao = p['situacao'] as Map<String, dynamic>?;
    final lances = _eventos
        .where((e) => descricoesLances.containsKey(e['tipo']))
        .toList()
        .reversed;
    final minuto = p['minuto'] as int;
    final relogio = switch (p['estado']) {
      'agendada' => 'Começa ${dataHoraBrasilia(p['agendadaPara'] as String)}',
      'encerrada' => 'Fim de jogo',
      _ => minuto == 45 ? "Intervalo · 45'" : "$minuto'",
    };
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                p['mandante'] as String,
                textAlign: TextAlign.end,
                style: tema.titleMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                '${p['golsMandante']} x ${p['golsVisitante']}',
                key: const Key('placar-ao-vivo'),
                style: tema.headlineMedium,
              ),
            ),
            Expanded(
              child: Text(p['visitante'] as String, style: tema.titleMedium),
            ),
          ],
        ),
        Text(
          relogio,
          key: const Key('relogio'),
          textAlign: TextAlign.center,
          style: tema.titleSmall,
        ),
        const SizedBox(height: 8),
        if (situacao != null)
          CampoAoVivo(
            situacao: situacao,
            ultimoLance: _eventos.isEmpty ? null : _eventos.last,
            meuLado: p['meuLado'] as String?,
          ),
        const SizedBox(height: 8),
        if (situacao != null && p['meuLado'] != null)
          _ResumoDoMeuTime(
            situacao: situacao[p['meuLado']] as Map<String, dynamic>,
          ),
        for (final e in lances)
          ListTile(
            dense: true,
            leading: Text("${e['minuto']}'"),
            title: Text(
              descreverLance(
                e,
                mandante: p['mandante'] as String,
                visitante: p['visitante'] as String,
                nomes: _nomes,
              ),
            ),
            trailing: Icon(iconesLances[e['tipo']]),
          ),
      ],
    );
  }
}

class _ResumoDoMeuTime extends StatelessWidget {
  const _ResumoDoMeuTime({required this.situacao});
  final Map<String, dynamic> situacao;

  @override
  Widget build(BuildContext context) {
    final f = Formacao.values.byName(situacao['formacao'] as String);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(
        'Seu time: ${f.nome} · ${nomesEstilos[situacao['estilo']]} · '
        'pressão ${((situacao['pressao'] as num) * 100).round()}% · '
        'substituições ${situacao['substituicoes']}/'
        '${situacao['maxSubstituicoes']}',
        textAlign: TextAlign.center,
      ),
    );
  }
}

/// Campo visto de cima. O mandante ataca para a direita. A bola vai para
/// a zona do último lance ou para o campo de ataque de quem tem a posse.
class CampoAoVivo extends StatelessWidget {
  const CampoAoVivo({
    super.key,
    required this.situacao,
    required this.ultimoLance,
    this.meuLado,
  });

  final Map<String, dynamic> situacao;
  final Map<String, dynamic>? ultimoLance;
  final String? meuLado;

  static const _profundidade = {
    Setor.goleiro: 0.05,
    Setor.defesa: 0.2,
    Setor.meio: 0.34,
    Setor.ataque: 0.46,
  };

  /// Posição (0 a 1) de cada atleta em campo de um lado.
  Map<String, Offset> _posicoesDoLado(String lado, bool comPosse) {
    final s = situacao[lado] as Map<String, dynamic>;
    final f = Formacao.values.byName(s['formacao'] as String);
    final emCampo = (s['emCampo'] as List).cast<String?>();
    final avanco = comPosse ? 0.08 : 0.0;
    final r = <String, Offset>{};
    for (final setor in Setor.values) {
      final vagas = [
        for (var i = 0; i < 11; i++)
          if (f.posicoes[i].setor == setor) i,
      ];
      for (var k = 0; k < vagas.length; k++) {
        final id = emCampo[vagas[k]];
        if (id == null) continue;
        var x = _profundidade[setor]! + (setor == Setor.goleiro ? 0 : avanco);
        if (lado == 'visitante') x = 1 - x;
        r[id] = Offset(x, (k + 1) / (vagas.length + 1));
      }
    }
    return r;
  }

  Offset _bola() {
    final e = ultimoLance;
    final zona = e?['zona'] as int?;
    if (zona != null) {
      final faixa = (zona - 1) ~/ 3;
      final linha = (zona - 1) % 3;
      return Offset((faixa + 0.5) / 6, (linha + 0.5) / 3);
    }
    final minuto = situacao['minuto'] as int? ?? 0;
    final y = 0.3 + 0.4 * ((minuto * 37) % 10) / 10;
    return switch (situacao['posse']) {
      'mandante' => Offset(0.62, y),
      'visitante' => Offset(0.38, y),
      _ => const Offset(0.5, 0.5),
    };
  }

  @override
  Widget build(BuildContext context) {
    final posse = situacao['posse'];
    final casa = _posicoesDoLado('mandante', posse == 'mandante');
    final fora = _posicoesDoLado('visitante', posse == 'visitante');
    final bola = _bola();
    const duracao = Duration(milliseconds: 700);
    return AspectRatio(
      aspectRatio: 1.55,
      child: LayoutBuilder(
        builder: (context, c) {
          Widget jogador(String lado, String id, Offset o, Color cor) =>
              AnimatedPositioned(
                key: ValueKey('jogador-$lado-$id'),
                duration: duracao,
                curve: Curves.easeInOut,
                left: o.dx * c.maxWidth - 7,
                top: o.dy * c.maxHeight - 7,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: cor,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: meuLado == lado
                          ? Colors.yellowAccent
                          : Colors.black26,
                      width: meuLado == lado ? 2 : 1,
                    ),
                  ),
                ),
              );
          return Container(
            key: const Key('campo-ao-vivo'),
            decoration: BoxDecoration(
              color: const Color(0xFF2E7D32),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white70, width: 2),
            ),
            child: Stack(
              children: [
                const Positioned.fill(
                  child: CustomPaint(painter: _LinhasDoCampo()),
                ),
                for (final MapEntry(:key, :value) in casa.entries)
                  jogador('mandante', key, value, Colors.white),
                for (final MapEntry(:key, :value) in fora.entries)
                  jogador('visitante', key, value, Colors.red.shade700),
                AnimatedPositioned(
                  key: const Key('bola'),
                  duration: duracao,
                  curve: Curves.easeOut,
                  left: bola.dx * c.maxWidth - 5,
                  top: bola.dy * c.maxHeight - 5,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: const BoxDecoration(
                      color: Colors.orangeAccent,
                      shape: BoxShape.circle,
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

class _LinhasDoCampo extends CustomPainter {
  const _LinhasDoCampo();

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = Colors.white54
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas
      ..drawLine(Offset(s.width / 2, 0), Offset(s.width / 2, s.height), p)
      ..drawCircle(Offset(s.width / 2, s.height / 2), s.height * 0.15, p)
      ..drawRect(
        Rect.fromLTWH(0, s.height * 0.25, s.width * 0.14, s.height * 0.5),
        p,
      )
      ..drawRect(
        Rect.fromLTWH(
          s.width * 0.86,
          s.height * 0.25,
          s.width * 0.14,
          s.height * 0.5,
        ),
        p,
      );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Painel do gestor durante o jogo. Devolve (via `Navigator.pop`) o pedido
/// a enviar: substituição ou mudança tática.
class PainelIntervencao extends StatefulWidget {
  const PainelIntervencao({
    super.key,
    required this.situacao,
    required this.nomes,
    required this.posicoes,
  });

  final Map<String, dynamic> situacao;
  final Map<String, dynamic> nomes;
  final Map<String, dynamic> posicoes;

  @override
  State<PainelIntervencao> createState() => _PainelIntervencaoState();
}

class _PainelIntervencaoState extends State<PainelIntervencao> {
  String? _sai;
  String? _entra;
  late String _formacao = widget.situacao['formacao'] as String;
  late String _estilo = widget.situacao['estilo'] as String;
  late double _pressao = (widget.situacao['pressao'] as num).toDouble();

  String _nome(String id) => widget.nomes[id] as String? ?? id;

  String _sigla(String id) {
    final p = widget.posicoes[id] as String?;
    return p == null ? '' : Posicao.values.byName(p).sigla;
  }

  String _condicao(String id) {
    final c = (widget.situacao['condicao'] as Map)[id] as num?;
    return c == null ? '' : '${(c * 100).round()}%';
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.situacao;
    final emCampo = (s['emCampo'] as List).whereType<String>().toList();
    final reservas = (s['reservas'] as List).cast<String>();
    final feitas = s['substituicoes'] as int;
    final maximo = s['maxSubstituicoes'] as int;
    final podeTrocar = feitas < maximo;
    final mudouTatica =
        _formacao != s['formacao'] ||
        _estilo != s['estilo'] ||
        (_pressao - (s['pressao'] as num)).abs() > 0.001;

    Widget atleta(String id, bool selecionado, VoidCallback aoTocar) =>
        ListTile(
          key: Key('atleta-$id'),
          dense: true,
          selected: selecionado,
          leading: Icon(
            selecionado ? Icons.check_circle : Icons.circle_outlined,
          ),
          title: Text('${_sigla(id)} ${_nome(id)}'),
          trailing: Text(_condicao(id)),
          onTap: podeTrocar ? aoTocar : null,
        );

    return DefaultTabController(
      length: 2,
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.75,
        child: Column(
          children: [
            const TabBar(
              tabs: [
                Tab(text: 'Substituição'),
                Tab(text: 'Tática'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          podeTrocar
                              ? 'Escolha quem sai e quem entra '
                                    '($feitas de $maximo feitas)'
                              : 'Limite de $maximo substituições atingido',
                        ),
                      ),
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: ListView(
                                children: [
                                  const ListTile(
                                    dense: true,
                                    title: Text('Sai (em campo)'),
                                  ),
                                  for (final id in emCampo)
                                    atleta(
                                      id,
                                      _sai == id,
                                      () => setState(() => _sai = id),
                                    ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: ListView(
                                children: [
                                  const ListTile(
                                    dense: true,
                                    title: Text('Entra (reservas)'),
                                  ),
                                  for (final id in reservas)
                                    atleta(
                                      id,
                                      _entra == id,
                                      () => setState(() => _entra = id),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: FilledButton(
                          key: const Key('botao-confirmar-substituicao'),
                          onPressed: _sai != null && _entra != null
                              ? () => Navigator.of(context).pop({
                                  'tipo': 'substituicao',
                                  'sai': _sai,
                                  'entra': _entra,
                                })
                              : null,
                          child: const Text('Confirmar substituição'),
                        ),
                      ),
                    ],
                  ),
                  ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      DropdownButton<String>(
                        key: const Key('painel-formacao'),
                        value: _formacao,
                        isExpanded: true,
                        items: [
                          for (final f in Formacao.values)
                            DropdownMenuItem(
                              value: f.name,
                              child: Text('Formação ${f.nome}'),
                            ),
                        ],
                        onChanged: (v) => setState(() => _formacao = v!),
                      ),
                      const SizedBox(height: 12),
                      SegmentedButton<String>(
                        key: const Key('painel-estilo'),
                        segments: [
                          for (final MapEntry(:key, :value)
                              in nomesEstilos.entries)
                            ButtonSegment(value: key, label: Text(value)),
                        ],
                        selected: {_estilo},
                        onSelectionChanged: (v) =>
                            setState(() => _estilo = v.first),
                      ),
                      const SizedBox(height: 12),
                      Text('Pressão: ${(_pressao * 100).round()}%'),
                      Slider(
                        key: const Key('painel-pressao'),
                        value: _pressao,
                        divisions: 20,
                        onChanged: (v) => setState(() => _pressao = v),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        key: const Key('botao-aplicar-tatica'),
                        onPressed: mudouTatica
                            ? () => Navigator.of(context).pop({
                                'tipo': 'tatica',
                                if (_formacao != s['formacao'])
                                  'formacao': _formacao,
                                if (_estilo != s['estilo']) 'estilo': _estilo,
                                if ((_pressao - (s['pressao'] as num)).abs() >
                                    0.001)
                                  'pressao': _pressao,
                              })
                            : null,
                        child: const Text('Aplicar mudança'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

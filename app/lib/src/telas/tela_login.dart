import 'package:material_ui/material_ui.dart';

import '../cliente_api.dart';
import '../config.dart';
import 'comum.dart';

/// Tela de login e cadastro.
class TelaLogin extends StatefulWidget {
  const TelaLogin({
    super.key,
    required this.api,
    required this.aoEntrar,
    this.aoTrocarServidor,
  });

  final ClienteApi api;

  /// Grava o novo endereço do servidor. Nulo esconde a opção (navegador).
  final Future<void> Function(String endereco)? aoTrocarServidor;

  /// Chamado com o token depois de login ou cadastro bem-sucedido.
  final void Function(String token) aoEntrar;

  @override
  State<TelaLogin> createState() => _TelaLoginState();
}

class _TelaLoginState extends State<TelaLogin> {
  final _form = GlobalKey<FormState>();
  final _nome = TextEditingController();
  final _email = TextEditingController();
  final _senha = TextEditingController();
  bool _cadastro = false;
  bool _enviando = false;

  @override
  void dispose() {
    _nome.dispose();
    _email.dispose();
    _senha.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _enviando = true);
    try {
      final r = _cadastro
          ? await widget.api.cadastrar(
              _nome.text.trim(),
              _email.text.trim(),
              _senha.text,
            )
          : await widget.api.entrar(_email.text.trim(), _senha.text);
      widget.aoEntrar(r['token'] as String);
    } catch (e) {
      if (mounted) mostrarErro(context, e);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  /// Pede o endereço do servidor (o IP do computador na rede Wi-Fi),
  /// confere se ele responde e grava.
  Future<void> _escolherServidor() async {
    final novo = await showDialog<String>(
      context: context,
      builder: (_) => _DialogoServidor(api: widget.api),
    );
    if (novo == null) return;
    await widget.aoTrocarServidor!(novo);
    if (mounted) {
      setState(() {});
      mostrarAviso(context, 'Servidor: $novo');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.sports_soccer,
                    size: 64,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Gestor de Futebol',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 24),
                  if (_cadastro)
                    TextFormField(
                      key: const Key('campo-nome'),
                      controller: _nome,
                      decoration: const InputDecoration(labelText: 'Seu nome'),
                      validator: (v) => (v ?? '').trim().length < 2
                          ? 'Informe seu nome'
                          : null,
                    ),
                  TextFormField(
                    key: const Key('campo-email'),
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'E-mail'),
                    validator: (v) =>
                        (v ?? '').contains('@') ? null : 'E-mail inválido',
                  ),
                  TextFormField(
                    key: const Key('campo-senha'),
                    controller: _senha,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Senha'),
                    validator: (v) =>
                        (v ?? '').length < 8 ? 'Mínimo de 8 caracteres' : null,
                    onFieldSubmitted: (_) => _enviar(),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    key: const Key('botao-enviar'),
                    onPressed: _enviando ? null : _enviar,
                    child: Text(_cadastro ? 'Criar conta' : 'Entrar'),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _cadastro = !_cadastro),
                    child: Text(
                      _cadastro
                          ? 'Já tenho conta'
                          : 'Não tem conta? Cadastre-se',
                    ),
                  ),
                  if (widget.aoTrocarServidor != null)
                    TextButton.icon(
                      key: const Key('botao-servidor'),
                      icon: const Icon(Icons.dns, size: 18),
                      label: Text('Servidor: ${widget.api.endereco}'),
                      onPressed: _enviando ? null : _escolherServidor,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pergunta o endereço do servidor e só aceita se ele responder.
class _DialogoServidor extends StatefulWidget {
  const _DialogoServidor({required this.api});

  final ClienteApi api;

  @override
  State<_DialogoServidor> createState() => _DialogoServidorState();
}

class _DialogoServidorState extends State<_DialogoServidor> {
  late final _campo = TextEditingController(text: widget.api.endereco);
  String? _erro;
  bool _testando = false;

  @override
  void dispose() {
    _campo.dispose();
    super.dispose();
  }

  Future<void> _testar() async {
    final endereco = normalizarEnderecoServidor(_campo.text);
    if (endereco == null) {
      setState(() => _erro = 'Digite o IP do computador, ex.: 192.168.0.10');
      return;
    }
    setState(() {
      _testando = true;
      _erro = null;
    });
    final anterior = widget.api.endereco;
    widget.api.endereco = endereco;
    final saude = await widget.api.verificarSaude();
    widget.api.endereco = anterior;
    if (!mounted) return;
    if (saude.ok) {
      Navigator.of(context).pop(endereco);
    } else {
      setState(() {
        _testando = false;
        _erro = '${saude.mensagem} em $endereco';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Endereço do servidor'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Digite o IP do computador onde o servidor está ligado. '
            'O celular precisa estar na mesma rede Wi-Fi.',
          ),
          TextField(
            key: const Key('campo-servidor'),
            controller: _campo,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              hintText: '192.168.0.10',
              errorText: _erro,
              errorMaxLines: 3,
            ),
            onSubmitted: (_) => _testar(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('botao-salvar-servidor'),
          onPressed: _testando ? null : _testar,
          child: Text(_testando ? 'Testando...' : 'Testar e salvar'),
        ),
      ],
    );
  }
}

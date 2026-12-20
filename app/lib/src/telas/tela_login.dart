import 'package:material_ui/material_ui.dart';

import '../cliente_api.dart';
import 'comum.dart';

/// Tela de login e cadastro.
class TelaLogin extends StatefulWidget {
  const TelaLogin({super.key, required this.api, required this.aoEntrar});

  final ClienteApi api;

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
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

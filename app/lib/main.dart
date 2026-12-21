import 'package:material_ui/material_ui.dart';

import 'src/cliente_api.dart';
import 'src/config.dart';
import 'src/sessao.dart';
import 'src/telas/tela_convite.dart';
import 'src/telas/tela_ligas.dart';
import 'src/telas/tela_login.dart';

void main() {
  runApp(
    AppFutebol(
      api: ClienteApi(enderecoApi()),
      codigoConvite: codigoConviteDaUrl(Uri.base),
    ),
  );
}

/// Lê o código de um link de convite como `.../#/convite/ABC123`.
String? codigoConviteDaUrl(Uri url) {
  final m = RegExp(r'convite/([A-Za-z0-9]{4,12})').firstMatch(url.toString());
  return m?.group(1)?.toUpperCase();
}

/// Raiz do aplicativo: decide entre login e "Minhas ligas".
class AppFutebol extends StatefulWidget {
  const AppFutebol({
    super.key,
    required this.api,
    this.armazem,
    this.codigoConvite,
  });

  final ClienteApi api;
  final ArmazemSessao? armazem;

  /// Código vindo de um link de convite, aberto logo após o login.
  final String? codigoConvite;

  @override
  State<AppFutebol> createState() => _AppFutebolState();
}

class _AppFutebolState extends State<AppFutebol> {
  final _navegador = GlobalKey<NavigatorState>();
  late final ArmazemSessao _armazem = widget.armazem ?? ArmazemSessao();
  bool _carregando = true;
  bool _logado = false;
  String? _convitePendenteDe;

  @override
  void initState() {
    super.initState();
    _convitePendenteDe = widget.codigoConvite;
    _restaurarSessao();
  }

  Future<void> _restaurarSessao() async {
    if (podeTrocarServidor) {
      final salvo = await _armazem.lerServidor();
      if (salvo != null && salvo.isNotEmpty) widget.api.endereco = salvo;
    }
    final token = await _armazem.ler();
    if (token != null) {
      widget.api.token = token;
      try {
        await widget.api.eu();
        _logado = true;
      } catch (_) {
        widget.api.token = null;
        await _armazem.apagar();
      }
    }
    setState(() => _carregando = false);
    if (_logado) _abrirConvitePendente();
  }

  Future<void> _aoEntrar(String token) async {
    await _armazem.salvar(token);
    setState(() => _logado = true);
    _abrirConvitePendente();
  }

  Future<void> _trocarServidor(String endereco) async {
    widget.api.endereco = endereco;
    await _armazem.salvarServidor(endereco);
  }

  Future<void> _sair() async {
    widget.api.token = null;
    await _armazem.apagar();
    setState(() => _logado = false);
  }

  void _abrirConvitePendente() {
    final codigo = _convitePendenteDe;
    if (codigo == null) return;
    _convitePendenteDe = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _navegador.currentState?.push(
        MaterialPageRoute<void>(
          builder: (_) => TelaConvite(api: widget.api, codigoInicial: codigo),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navegador,
      title: 'Gestor de Futebol',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1B7F3B)),
        useMaterial3: true,
      ),
      home: _carregando
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : _logado
          ? TelaLigas(api: widget.api, aoSair: _sair)
          : TelaLogin(
              api: widget.api,
              aoEntrar: _aoEntrar,
              aoTrocarServidor: podeTrocarServidor ? _trocarServidor : null,
            ),
    );
  }
}

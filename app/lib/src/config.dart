import 'package:flutter/foundation.dart';

/// Endereço da API.
///
/// Pode ser fixado ao compilar o app:
///   flutter run --dart-define=API_URL=http://192.168.0.10:8080
///
/// Sem isso:
/// - no navegador, o app compilado (`flutter build web`) é servido pela
///   própria API, então usa o mesmo endereço da página. Assim o celular que
///   abre `http://192.168.0.10:8080` fala com o servidor desse endereço. Em
///   desenvolvimento (`flutter run -d chrome`), a API fica na porta 8080 do
///   mesmo computador;
/// - no celular (app instalado), usa o endereço escolhido na tela de login
///   ([salvo]); sem ele, o emulador Android enxerga o computador como
///   10.0.2.2 e o Windows usa localhost.
String enderecoApi({String? salvo, Uri? pagina, bool? release}) {
  const definido = String.fromEnvironment('API_URL');
  if (definido.isNotEmpty) return definido;
  if (kIsWeb || pagina != null) {
    final p = pagina ?? Uri.base;
    return (release ?? kReleaseMode)
        ? p.origin
        : '${p.scheme}://${p.host}:8080';
  }
  if (salvo != null && salvo.isNotEmpty) return salvo;
  if (defaultTargetPlatform == TargetPlatform.android) {
    return 'http://10.0.2.2:8080';
  }
  return 'http://localhost:8080';
}

/// O endereço do servidor pode ser trocado na tela de login? Só no app
/// instalado: no navegador ele vem da própria página.
bool get podeTrocarServidor =>
    !kIsWeb && const String.fromEnvironment('API_URL').isEmpty;

/// Normaliza o que a pessoa digitou: `192.168.0.10` vira
/// `http://192.168.0.10:8080`. Devolve null se não der para entender.
String? normalizarEnderecoServidor(String texto) {
  var t = texto.trim();
  if (t.isEmpty) return null;
  if (!t.contains('://')) t = 'http://$t';
  final u = Uri.tryParse(t);
  if (u == null || u.host.isEmpty || !u.scheme.startsWith('http')) {
    return null;
  }
  final porta = u.hasPort ? u.port : (u.scheme == 'https' ? 443 : 8080);
  final padrao = (u.scheme == 'https' && porta == 443);
  return '${u.scheme}://${u.host}${padrao ? '' : ':$porta'}';
}

/// Link de convite para mandar aos amigos. No navegador, aponta para o
/// mesmo endereço em que o app está aberto (funciona no celular da rede).
/// No app instalado, não há link: os amigos usam o código.
String? linkConvite(String codigo, {Uri? pagina}) {
  if (!kIsWeb && pagina == null) return null;
  final p = pagina ?? Uri.base;
  return '${p.origin}${p.path}#/convite/$codigo';
}

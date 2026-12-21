import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf_static/shelf_static.dart';

/// Serve o app (versão para navegador) na mesma porta da API.
///
/// Assim, qualquer celular na mesma rede Wi-Fi abre o jogo no navegador em
/// `http://IP-DO-COMPUTADOR:8080`, sem instalar nada. A pasta vem de
/// `flutter build web` (app/build/web). Se ela não existir ou estiver vazia,
/// só a API responde, como antes.
Handler comAppWeb(Handler api, String pastaWeb) {
  final pasta = Directory(pastaWeb);
  if (!File('${pasta.path}/index.html').existsSync()) return api;
  final arquivos = createStaticHandler(pasta.path,
      defaultDocument: 'index.html', useHeaderBytesForContentType: true);
  return (Request req) async {
    // Só a página inicial e os arquivos do app; o resto é da API.
    if (req.method == 'GET' || req.method == 'HEAD') {
      final resp = await arquivos(req);
      if (resp.statusCode != 404) {
        // O index.html muda a cada versão: o navegador não deve guardá-lo.
        return req.url.path.isEmpty || req.url.path == 'index.html'
            ? resp.change(headers: {'cache-control': 'no-cache'})
            : resp;
      }
    }
    return api(req);
  };
}

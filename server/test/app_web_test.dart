import 'dart:io';

import 'package:servidor/servidor.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  late Directory pasta;
  Response api(Request req) => Response(404,
      body: '{"erro":"Liga não encontrada"}',
      headers: {'content-type': 'application/json'});

  setUp(() async {
    pasta = await Directory.systemTemp.createTemp('web');
    await File('${pasta.path}/index.html').writeAsString('<html>app</html>');
    await File('${pasta.path}/main.dart.js').writeAsString('// js');
  });
  tearDown(() => pasta.delete(recursive: true));

  Future<Response> pedir(Handler h, String metodo, String caminho) =>
      Future.value(h(Request(metodo, Uri.parse('http://x$caminho'))));

  test('serve a página do app e os arquivos na mesma porta da API', () async {
    final h = comAppWeb(api, pasta.path);
    final inicio = await pedir(h, 'GET', '/');
    expect(inicio.statusCode, 200);
    expect(await inicio.readAsString(), contains('app'));
    expect(inicio.headers['cache-control'], 'no-cache');
    expect((await pedir(h, 'GET', '/main.dart.js')).statusCode, 200);
  });

  test('o que não é arquivo do app segue para a API, com a resposta dela',
      () async {
    final h = comAppWeb(api, pasta.path);
    final r = await pedir(h, 'GET', '/ligas/99');
    expect(r.statusCode, 404);
    expect(await r.readAsString(), contains('Liga não encontrada'));
    expect((await pedir(h, 'POST', '/main.dart.js')).statusCode, 404);
  });

  test('sem o app compilado, só a API responde', () {
    final semApp = comAppWeb(api, '${pasta.path}/nao-existe');
    expect(identical(semApp, api), isTrue);
  });
}

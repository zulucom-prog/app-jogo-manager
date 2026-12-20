import 'dart:convert';

import 'package:app_futebol/src/cliente_api.dart';
import 'package:app_futebol/src/telas/tela_tatica.dart';
import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final clube = Gerador(7).clube(70);
  final inicial = escalarAutomaticamente(clube, Formacao.f442);
  late List<Map<String, dynamic>> salvos;

  MockClient servidor() => MockClient((req) async {
    http.Response json(Object o) => http.Response(
      jsonEncode(o),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
    if (req.method == 'GET' && req.url.path == '/clubes/1/elenco') {
      return json({
        'id': 1,
        'nome': clube.nome,
        'saldo': 1000,
        'atletas': [
          for (final a in clube.elenco) {...a.toJson(), 'geral': a.geral},
        ],
      });
    }
    if (req.method == 'GET' && req.url.path == '/clubes/1/tatica') {
      return json({...inicial.toJson(), 'autor': 'ia', 'sugerida': false});
    }
    if (req.method == 'PUT' && req.url.path == '/clubes/1/tatica') {
      final corpo = jsonDecode(req.body) as Map<String, dynamic>;
      salvos.add(corpo);
      return json({...corpo, 'autor': 'humano', 'sugerida': false});
    }
    return http.Response('{"erro":"inesperado"}', 500);
  });

  Future<void> montar(WidgetTester tester) async {
    salvos = [];
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EditorTatica(
            api: ClienteApi('http://t', cliente: servidor()),
            clubeId: 1,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('mostra os 11 titulares no campo e a origem da tática', (
    tester,
  ) async {
    await montar(tester);
    for (var i = 0; i < 11; i++) {
      expect(find.byKey(Key('vaga-$i')), findsOneWidget);
    }
    expect(find.text('Tática deixada pela IA'), findsOneWidget);
    final salvar = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Tática salva'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(salvar.onPressed, isNull, reason: 'nada mudou ainda');
  });

  testWidgets('trocar um titular por reserva e salvar envia 11 atletas', (
    tester,
  ) async {
    await montar(tester);
    final reserva = clube.elenco.firstWhere(
      (a) => !inicial.titulares.contains(a.id) && a.posicao == Posicao.atacante,
    );
    await tester.tap(find.byKey(const Key('vaga-10')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('opcao-${reserva.id}')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('botao-salvar-tatica')));
    await tester.pumpAndSettle();
    expect(salvos, hasLength(1));
    final titulares = (salvos.single['titulares'] as List).cast<String>();
    expect(titulares[10], reserva.id);
    expect(titulares.toSet(), hasLength(11));
    expect(find.text('Tática salva'), findsWidgets);
  });

  testWidgets('escolher outro titular troca os dois de lugar', (tester) async {
    await montar(tester);
    // Um meia titular aparece perto do topo da lista de opções do ataque.
    final meia = inicial.titulares[8];
    final atacante = inicial.titulares[10];
    await tester.tap(find.byKey(const Key('vaga-10')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('opcao-$meia')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('botao-salvar-tatica')));
    await tester.pumpAndSettle();
    final titulares = (salvos.single['titulares'] as List).cast<String>();
    expect(titulares[10], meia);
    expect(titulares[8], atacante);
    expect(titulares.toSet(), hasLength(11));
  });

  testWidgets('estilo, pressão e formação vão no salvamento', (tester) async {
    await montar(tester);
    await tester.tap(find.text('Ofensivo'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('seletor-formacao')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('4-3-3').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('botao-automatica')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('botao-salvar-tatica')));
    await tester.pumpAndSettle();
    final s = salvos.single;
    expect(s['estilo'], 'ofensivo');
    expect(s['formacao'], 'f433');
    final esperado = escalarAutomaticamente(clube, Formacao.f433).titulares;
    expect(s['titulares'], esperado);
  });
}

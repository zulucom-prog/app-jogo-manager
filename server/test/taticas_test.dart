import 'package:postgres/postgres.dart';
import 'package:servidor/servidor.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

import 'apoio.dart';

void main() {
  late Pool<void> banco;
  late Handler api;
  late ClienteTeste gestor;
  late int ligaId;
  late int meuClube;
  late int outroClube;
  late List<String> elenco;

  setUp(() async {
    banco = await bancoDeTesteLimpo();
    api = criarApi(banco, seguranca: Seguranca(iteracoes: 1000));
    gestor = ClienteTeste(api);
    await gestor.cadastrar('Gestor', 'g@x.com');
    final (_, liga) = await gestor
        .chamar('POST', '/ligas', {'nome': 'Liga', 'quantidadeClubes': 4});
    ligaId = liga['id'] as int;
    final codigo = liga['codigoConvite'];
    final (_, previa) = await gestor.chamar('GET', '/convites/$codigo');
    meuClube = previa['clubes'][0]['id'] as int;
    outroClube = previa['clubes'][1]['id'] as int;
    await gestor
        .chamar('POST', '/convites/$codigo/entrar', {'clubeId': meuClube});
    final (_, e) = await gestor.chamar('GET', '/clubes/$meuClube/elenco');
    elenco = [for (final a in e['atletas']) a['id'] as String];
  });
  tearDown(() => banco.close());

  test('IA deixa tática salva para todos os clubes ao criar a liga', () async {
    final r = await banco.execute(
        Sql.named(
            "SELECT count(DISTINCT clube_id) FROM tatica t JOIN clube c ON c.id = t.clube_id "
            "WHERE c.universo_id = @u AND t.autor = 'ia'"),
        parameters: {'u': ligaId});
    expect(r.first[0], 4);
  });

  test('gestor vê a tática vigente com 11 titulares do elenco', () async {
    final (st, t) = await gestor.chamar('GET', '/clubes/$meuClube/tatica');
    expect(st, 200);
    final titulares = (t['titulares'] as List).cast<String>();
    expect(titulares.toSet(), hasLength(11));
    expect(titulares.every(elenco.contains), isTrue);
  });

  test('salvar tática válida vira a última tática válida', () async {
    final (_, sug) = await gestor.chamar(
        'POST', '/clubes/$meuClube/tatica/sugestao', {'formacao': 'f433'});
    final (st, salva) = await gestor.chamar('PUT', '/clubes/$meuClube/tatica', {
      'formacao': 'f433',
      'titulares': sug['titulares'],
      'estilo': 'ofensivo',
      'pressao': 0.8,
    });
    expect(st, 200, reason: '$salva');
    expect(salva['autor'], 'humano');
    expect(salva['sugerida'], isFalse);

    final (_, vigente) = await gestor.chamar('GET', '/clubes/$meuClube/tatica');
    expect(vigente['formacao'], 'f433');
    expect(vigente['estilo'], 'ofensivo');
    expect(vigente['pressao'], 0.8);
    expect(vigente['titulares'], sug['titulares']);
  });

  test('tática inválida é recusada e a anterior continua valendo', () async {
    final (_, antes) = await gestor.chamar('GET', '/clubes/$meuClube/tatica');
    final (_, outro) = await gestor.chamar('GET', '/ligas/$ligaId');
    expect(outro, isNotNull);
    final casos = [
      {'formacao': 'f442', 'titulares': elenco.take(10).toList()},
      {
        'formacao': 'f442',
        'titulares': [...elenco.take(10), elenco.first]
      },
      {'formacao': 'f999', 'titulares': elenco.take(11).toList()},
      {'formacao': 'f442', 'titulares': elenco.take(11).toList(), 'pressao': 2},
      {
        'formacao': 'f442',
        'titulares': elenco.take(11).toList(),
        'estilo': 'x'
      },
      {
        'formacao': 'f442',
        'titulares': [...elenco.take(10), '999999']
      },
    ];
    for (final c in casos) {
      final (st, corpo) =
          await gestor.chamar('PUT', '/clubes/$meuClube/tatica', c);
      expect(st, 400, reason: '$c -> $corpo');
    }
    final (_, depois) = await gestor.chamar('GET', '/clubes/$meuClube/tatica');
    expect(depois['titulares'], antes['titulares']);
  });

  test('ninguém vê nem muda a tática de clube que não administra', () async {
    expect((await gestor.chamar('GET', '/clubes/$outroClube/tatica')).$1, 403);
    expect(
        (await gestor.chamar('PUT', '/clubes/$outroClube/tatica',
                {'formacao': 'f442', 'titulares': elenco.take(11).toList()}))
            .$1,
        403);
  });

  test('clube sem tática salva recebe sugestão automática', () async {
    await banco.execute(Sql.named('DELETE FROM tatica WHERE clube_id = @c'),
        parameters: {'c': meuClube});
    final (_, t) = await gestor.chamar('GET', '/clubes/$meuClube/tatica');
    expect(t['sugerida'], isTrue);
    expect(t['titulares'], hasLength(11));
  });
}

import 'dart:convert';

import 'package:postgres/postgres.dart';
import 'package:servidor/servidor.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

import 'apoio.dart';

/// Cliente de teste que chama a API sem abrir porta de rede.
class ClienteTeste {
  ClienteTeste(this.api);
  final Handler api;
  String? token;

  Future<(int, dynamic)> chamar(String metodo, String caminho,
      [Map<String, dynamic>? corpo]) async {
    final resp = await api(Request(
      metodo,
      Uri.parse('http://localhost$caminho'),
      body: corpo == null ? null : jsonEncode(corpo),
      headers: {if (token != null) 'authorization': 'Bearer $token'},
    ));
    final texto = await resp.readAsString();
    return (resp.statusCode, texto.isEmpty ? null : jsonDecode(texto));
  }

  Future<void> cadastrar(String nome, String email) async {
    final (st, corpo) = await chamar('POST', '/contas',
        {'nome': nome, 'email': email, 'senha': 'senha-segura'});
    expect(st, 201, reason: '$corpo');
    token = corpo['token'] as String;
  }
}

void main() {
  late Pool<void> banco;
  late Handler api;

  setUp(() async {
    banco = await bancoDeTesteLimpo();
    api = criarApi(banco,
        seguranca: Seguranca(iteracoes: 1000), urlApp: 'http://app.teste');
  });
  tearDown(() => banco.close());

  group('contas', () {
    test('cadastro devolve token que dá acesso a /eu', () async {
      final c = ClienteTeste(api);
      await c.cadastrar('Telmo', 'Telmo@Exemplo.com');
      final (st, eu) = await c.chamar('GET', '/eu');
      expect(st, 200);
      expect(eu['email'], 'telmo@exemplo.com');
      expect(eu['nome'], 'Telmo');
    });

    test('e-mail repetido é recusado', () async {
      await ClienteTeste(api).cadastrar('Ana', 'a@x.com');
      final (st, corpo) = await ClienteTeste(api).chamar('POST', '/contas',
          {'nome': 'Outro', 'email': 'a@x.com', 'senha': '12345678'});
      expect(st, 409);
      expect(corpo['erro'], contains('Já existe'));
    });

    test('valida e-mail, senha e nome', () async {
      final c = ClienteTeste(api);
      for (final dados in [
        {'nome': 'Ana', 'email': 'sem-arroba', 'senha': '12345678'},
        {'nome': 'Ana', 'email': 'a@x.com', 'senha': 'curta'},
        {'nome': 'A', 'email': 'a@x.com', 'senha': '12345678'},
        {'email': 'a@x.com', 'senha': '12345678'},
      ]) {
        final (st, _) = await c.chamar('POST', '/contas', dados);
        expect(st, 400, reason: '$dados');
      }
    });

    test('login com senha certa funciona e com senha errada não', () async {
      await ClienteTeste(api).cadastrar('Ana', 'ana@x.com');
      final c = ClienteTeste(api);
      var (st, corpo) = await c.chamar(
          'POST', '/sessoes', {'email': 'ana@x.com', 'senha': 'errada123'});
      expect(st, 401);
      (st, corpo) = await c.chamar(
          'POST', '/sessoes', {'email': 'ANA@x.com', 'senha': 'senha-segura'});
      expect(st, 200);
      expect(corpo['token'], isNotEmpty);
    });

    test('rotas protegidas exigem token válido', () async {
      final c = ClienteTeste(api);
      expect((await c.chamar('GET', '/ligas')).$1, 401);
      c.token = 'token-inventado';
      expect((await c.chamar('GET', '/ligas')).$1, 401);
    });

    test('senha não é guardada em texto puro', () async {
      await ClienteTeste(api).cadastrar('Ana', 'ana@x.com');
      final r = await banco.execute('SELECT senha_hash FROM usuario');
      expect(r.first[0], startsWith('pbkdf2\$'));
      expect(r.first[0], isNot(contains('senha-segura')));
    });
  });

  group('ligas', () {
    late ClienteTeste org;
    setUp(() async {
      org = ClienteTeste(api);
      await org.cadastrar('Organizador', 'org@x.com');
    });

    Future<Map<String, dynamic>> criarLiga({int clubes = 8}) async {
      final (st, liga) = await org.chamar('POST', '/ligas', {
        'nome': 'Liga dos Amigos',
        'quantidadeClubes': clubes,
        'completarComIa': true,
        'saldoInicial': 15000000,
        'diasDaSemana': [3, 7],
        'horario': '21:30',
      });
      expect(st, 201, reason: '$liga');
      return liga as Map<String, dynamic>;
    }

    test('criar liga gera clubes com 22 atletas e código de convite', () async {
      final liga = await criarLiga();
      expect(liga['codigoConvite'], matches(RegExp(r'^[A-Z2-9]{6}$')));
      expect(liga['linkConvite'],
          'http://app.teste/#/convite/${liga['codigoConvite']}');
      final (_, det) = await org.chamar('GET', '/ligas/${liga['id']}');
      final clubes = det['clubes'] as List;
      expect(clubes, hasLength(8));
      expect(clubes.every((c) => c['livre'] == true), isTrue);
      final (_, elenco) =
          await org.chamar('GET', '/clubes/${clubes.first['id']}/elenco');
      expect(elenco['atletas'], hasLength(22));
      expect(elenco['saldo'], 15000000);
    });

    test('valida a configuração da liga', () async {
      for (final dados in [
        {'nome': 'Liga', 'quantidadeClubes': 3},
        {'nome': 'Liga', 'quantidadeClubes': 21},
        {'nome': 'L', 'quantidadeClubes': 8},
        {'nome': 'Liga', 'quantidadeClubes': 8, 'horario': '25:00'},
        {
          'nome': 'Liga',
          'quantidadeClubes': 8,
          'diasDaSemana': [0]
        },
      ]) {
        final (st, _) = await org.chamar('POST', '/ligas', dados);
        expect(st, 400, reason: '$dados');
      }
    });

    test('dois participantes entram na mesma liga com clubes diferentes',
        () async {
      final liga = await criarLiga();
      final codigo = liga['codigoConvite'];
      final amigo = ClienteTeste(api);
      await amigo.cadastrar('Amigo', 'amigo@x.com');

      final (stPrev, previa) = await amigo.chamar('GET', '/convites/$codigo');
      expect(stPrev, 200);
      final clubes = previa['clubes'] as List;

      var (st, _) = await org.chamar(
          'POST', '/convites/$codigo/entrar', {'clubeId': clubes[0]['id']});
      expect(st, 200);
      (st, _) = await amigo.chamar(
          'POST',
          '/convites/${codigo.toLowerCase()}/entrar',
          {'clubeId': clubes[1]['id']});
      expect(st, 200);

      final (_, det) = await amigo.chamar('GET', '/ligas/${liga['id']}');
      expect(det['meuClubeId'], clubes[1]['id']);
      final humanos = (det['clubes'] as List)
          .where((c) => c['controlador'] == 'humano')
          .map((c) => c['gestor'])
          .toSet();
      expect(humanos, {'Organizador', 'Amigo'});

      final (_, minhas) = await amigo.chamar('GET', '/ligas');
      expect(minhas, hasLength(1));
      expect(minhas.first['clubeNome'], clubes[1]['nome']);
    });

    test('clube já escolhido e segunda entrada são recusados', () async {
      final liga = await criarLiga();
      final codigo = liga['codigoConvite'];
      final (_, previa) = await org.chamar('GET', '/convites/$codigo');
      final c0 = previa['clubes'][0]['id'];
      final c1 = previa['clubes'][1]['id'];
      await org.chamar('POST', '/convites/$codigo/entrar', {'clubeId': c0});

      final amigo = ClienteTeste(api);
      await amigo.cadastrar('Amigo', 'amigo@x.com');
      var (st, corpo) = await amigo
          .chamar('POST', '/convites/$codigo/entrar', {'clubeId': c0});
      expect(st, 409);
      expect(corpo['erro'], contains('já tem um gestor'));

      (st, corpo) =
          await org.chamar('POST', '/convites/$codigo/entrar', {'clubeId': c1});
      expect(st, 409);
      expect(corpo['erro'], contains('já participa'));
    });

    test('dois pedidos simultâneos pelo mesmo clube: só um vence', () async {
      final liga = await criarLiga();
      final codigo = liga['codigoConvite'];
      final (_, previa) = await org.chamar('GET', '/convites/$codigo');
      final alvo = previa['clubes'][0]['id'];
      final rivais = <ClienteTeste>[];
      for (var i = 0; i < 5; i++) {
        final c = ClienteTeste(api);
        await c.cadastrar('Rival $i', 'rival$i@x.com');
        rivais.add(c);
      }
      final resultados = await Future.wait(rivais.map((c) =>
          c.chamar('POST', '/convites/$codigo/entrar', {'clubeId': alvo})));
      expect(resultados.where((r) => r.$1 == 200), hasLength(1));
      expect(resultados.where((r) => r.$1 == 409), hasLength(4));
    });

    test('código inexistente e liga de outros não são visíveis', () async {
      final liga = await criarLiga();
      final estranho = ClienteTeste(api);
      await estranho.cadastrar('Estranho', 'e@x.com');
      expect((await estranho.chamar('GET', '/convites/ZZZZZZ')).$1, 404);
      expect((await estranho.chamar('GET', '/ligas/${liga['id']}')).$1, 404);
      final (_, det) = await org.chamar('GET', '/ligas/${liga['id']}');
      final clube = det['clubes'][0]['id'];
      expect((await estranho.chamar('GET', '/clubes/$clube/elenco')).$1, 404);
    });

    test('organizador vê a liga em "minhas ligas" antes de escolher clube',
        () async {
      await criarLiga();
      final (_, minhas) = await org.chamar('GET', '/ligas');
      expect(minhas, hasLength(1));
      expect(minhas.first['organizador'], isTrue);
      expect(minhas.first['clubeId'], isNull);
    });

    test('ações ficam registradas na auditoria', () async {
      final liga = await criarLiga();
      final (_, previa) =
          await org.chamar('GET', '/convites/${liga['codigoConvite']}');
      await org.chamar('POST', '/convites/${liga['codigoConvite']}/entrar',
          {'clubeId': previa['clubes'][0]['id']});
      final r = await banco.execute('SELECT acao FROM auditoria ORDER BY id');
      expect(r.map((x) => x[0]), ['criar_liga', 'assumir_clube']);
    });
  });
}

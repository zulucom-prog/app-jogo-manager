import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';
import 'package:postgres/postgres.dart';
import 'package:servidor/servidor.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

/// Abre o banco de TESTE (nunca o banco principal), apaga tudo e aplica
/// as migrações do zero. Por padrão usa o banco `futebol_teste`.
Future<Pool<void>> bancoDeTesteLimpo() async {
  final env = Map<String, String>.from(Platform.environment);
  env['DB_NAME'] = env['DB_TEST_NAME'] ?? 'futebol_teste';
  final config = Config.doAmbiente(env);
  final banco = abrirBanco(config, maxConexoes: 10);
  await aguardarBanco(banco, limite: const Duration(seconds: 10));
  await banco.execute('DROP SCHEMA public CASCADE');
  await banco.execute('CREATE SCHEMA public');
  await aplicarMigracoes(banco, 'migrations');
  return banco;
}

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

/// Refaz uma partida do zero a partir da semente, das táticas gravadas e
/// das intervenções aplicadas (do gestor e da IA), na ordem em que valeram.
Future<SimulacaoPartida> refazerPartida(Session banco, int partidaId) async {
  final p = (await banco.execute(
          Sql.named('SELECT mandante_id, visitante_id, semente, dados '
              'FROM partida WHERE id = @id'),
          parameters: {'id': partidaId}))
      .first;
  final dados = p[3] as Map;
  Clube clube(String chave) =>
      Clube.fromJson(Map<String, dynamic>.from(dados[chave] as Map));
  final sim = SimulacaoPartida(
    mandante: clube('clubeMandante'),
    taticaMandante: Tatica.fromJson(
        Map<String, dynamic>.from(dados['taticaMandante'] as Map)),
    visitante: clube('clubeVisitante'),
    taticaVisitante: Tatica.fromJson(
        Map<String, dynamic>.from(dados['taticaVisitante'] as Map)),
    semente: p[2] as int,
  );
  final aplicadas = await banco.execute(
      Sql.named('SELECT lado, dados, minuto_aplicada FROM '
          "intervencao_partida WHERE partida_id = @p AND estado = 'aplicada' "
          'ORDER BY minuto_aplicada, id'),
      parameters: {'p': partidaId});
  var k = 0;
  while (!sim.terminou) {
    while (k < aplicadas.length && aplicadas[k][2] == sim.minuto) {
      sim.intervir(
          Lado.values.byName(aplicadas[k][0] as String),
          Intervencao.fromJson(
              Map<String, dynamic>.from(aplicadas[k][1] as Map)));
      k++;
    }
    sim.proximoMinuto();
  }
  return sim;
}

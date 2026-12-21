import 'dart:convert';

import 'package:engine/engine.dart';
import 'package:postgres/postgres.dart';

import 'fila.dart';
import 'partidas.dart';
import 'repositorio.dart';
import 'taticas.dart';

/// Virada de temporada: o universo da liga não acaba.
///
/// Quando a última partida da temporada termina, o worker:
/// 1. encerra a temporada e guarda o campeão e a tabela final;
/// 2. faz os atletas envelhecerem um ano e evoluírem (jovens melhoram,
///    veteranos caem), de forma reproduzível pela semente da liga;
/// 3. atualiza o nível dos clubes e a escalação dos clubes da IA;
/// 4. cria a temporada seguinte com os mesmos clubes, no mesmo ritmo.
///
/// Tudo numa transação só: ou a virada acontece inteira, ou não acontece.
class Temporadas {
  Temporadas(this._banco, this._partidas) : _taticas = Taticas(_banco);

  final Pool<void> _banco;
  final Partidas _partidas;
  final Taticas _taticas;

  /// Executor da tarefa `virar_temporada`. Idempotente.
  Future<void> virar(Tarefa tarefa, {DateTime? agora}) async {
    final competicaoId = tarefa.dados['competicaoId'] as int;
    await _banco.runTx((tx) async {
      final r = await tx.execute(
        Sql.named('''
          SELECT t.id, t.numero, t.estado, t.universo_id, k.intervalo_minutos,
                 u.configuracao, u.semente
          FROM competicao k
          JOIN temporada t ON t.id = k.temporada_id
          JOIN universo u ON u.id = t.universo_id
          WHERE k.id = @c
          FOR UPDATE OF t
        '''),
        parameters: {'c': competicaoId},
      );
      if (r.isEmpty) throw StateError('Competição $competicaoId não existe');
      final x = r.first;
      if (x[2] == 'encerrada') return;
      final faltam = await tx.execute(
        Sql.named('SELECT count(*) FROM partida WHERE competicao_id = @c '
            "AND estado <> 'encerrada'"),
        parameters: {'c': competicaoId},
      );
      if (faltam.first[0] != 0) {
        throw StateError('A temporada ainda tem partidas por jogar');
      }
      final temporadaId = x[0] as int;
      final numero = x[1] as int;
      final ligaId = x[3] as int;
      final config = Map<String, dynamic>.from(x[5] as Map);
      final semente = x[6] as int;

      // 1. Campeão e tabela final.
      final tabela = await Partidas.tabela(tx, competicaoId);
      final campeao = tabela.first;
      await tx.execute(
        Sql.named("UPDATE temporada SET estado = 'encerrada', "
            'encerrada_em = now(), dados = @d::jsonb WHERE id = @id'),
        parameters: {
          'id': temporadaId,
          'd': jsonEncode({
            'campeao': {
              'clubeId': campeao['clubeId'],
              'clube': campeao['clube'],
              'pontos': campeao['pontos'],
            },
            'classificacao': tabela,
          }),
        },
      );

      // 2. Atletas um ano mais velhos.
      final atletas = await tx.execute(
        Sql.named('SELECT id, nome, idade, posicao, secundarias, atributos, '
            'clube_id FROM atleta WHERE universo_id = @u ORDER BY id'),
        parameters: {'u': ligaId},
      );
      final geraisPorClube = <int, List<int>>{};
      for (final linha in atletas) {
        final antes = Repositorio.atletaDaLinha(linha);
        final depois = evoluir(
            antes, Aleatorio.derivado(semente, numero, linha[0] as int));
        await tx.execute(
          Sql.named('UPDATE atleta SET idade = @i, atributos = @a::jsonb '
              'WHERE id = @id'),
          parameters: {
            'id': linha[0],
            'i': depois.idade,
            'a': jsonEncode(depois.atributos.toJson()),
          },
        );
        if (linha[6] case final int clubeId) {
          geraisPorClube.putIfAbsent(clubeId, () => []).add(depois.geral);
        }
      }

      // 3. Nível dos clubes e escalação da IA com os atletas evoluídos.
      for (final MapEntry(key: clubeId, value: gerais)
          in geraisPorClube.entries) {
        final nivel = gerais.reduce((a, b) => a + b) / gerais.length;
        await tx.execute(
          Sql.named('UPDATE clube SET nivel = @n WHERE id = @id'),
          parameters: {'id': clubeId, 'n': nivel.toStringAsFixed(2)},
        );
      }
      await _taticas.escalarClubesDaIa(tx, ligaId);

      // 4. Próxima temporada, mesmos clubes e mesmo ritmo.
      final clubes = [
        for (final c in await tx.execute(
            Sql.named(
                'SELECT id FROM clube WHERE universo_id = @u ORDER BY id'),
            parameters: {'u': ligaId}))
          c[0] as int
      ];
      final nova = await _partidas.criarTemporada(
        tx,
        ligaId: ligaId,
        numero: numero + 1,
        clubes: clubes,
        config: config,
        depoisDe: (agora ?? DateTime.now()).toUtc(),
        intervaloMinutos: x[4] as int?,
      );
      await tx.execute(
        Sql.named('INSERT INTO auditoria (universo_id, usuario_id, acao, '
            "dados) VALUES (@u, NULL, 'virar_temporada', @d::jsonb)"),
        parameters: {
          'u': ligaId,
          'd': jsonEncode({
            'temporadaEncerrada': numero,
            'campeao': campeao['clube'],
            'novaTemporada': numero + 1,
            'primeiraRodada': nova['primeiraRodada'],
          }),
        },
      );
    });
  }
}

import 'dart:convert';
import 'dart:math';

import 'package:engine/engine.dart';
import 'package:postgres/postgres.dart';

import 'calendario.dart';
import 'fila.dart';
import 'http_util.dart';
import 'ligas.dart';
import 'repositorio.dart';
import 'taticas.dart';

/// Temporadas, calendário, execução das partidas e classificação.
class Partidas {
  Partidas(this._banco, this._ligas) : _taticas = Taticas(_banco);

  final Pool<void> _banco;
  final Ligas _ligas;
  final Taticas _taticas;
  static final _aleatorio = Random.secure();

  /// Tipo de tarefa da fila que simula uma partida.
  static const tarefaSimular = 'simular_partida';

  // -------------------------------------------------------------------
  // Início da liga
  // -------------------------------------------------------------------

  /// O organizador inicia a liga: gera a tabela, agenda as partidas e as
  /// coloca na fila do worker.
  ///
  /// [agora] existe para os testes. `intervaloMinutos` (opcional, 1 a 1440)
  /// faz uma rodada a cada N minutos a partir de agora, útil para testar
  /// sem esperar os dias de jogo.
  Future<Map<String, dynamic>> iniciar(
      int usuarioId, int ligaId, Map<String, dynamic> d,
      {DateTime? agora}) async {
    final intervalo = campoOpcional<int>(d, 'intervaloMinutos');
    if (intervalo != null && (intervalo < 1 || intervalo > 1440)) {
      throw ErroApi(400, 'Intervalo deve ficar entre 1 e 1440 minutos');
    }
    final momento = (agora ?? DateTime.now()).toUtc();

    return _banco.runTx((tx) async {
      final u = await tx.execute(
        Sql.named('SELECT organizador_id, estado, configuracao FROM universo '
            'WHERE id = @id FOR UPDATE'),
        parameters: {'id': ligaId},
      );
      if (u.isEmpty) throw ErroApi(404, 'Liga não encontrada');
      if (u.first[0] != usuarioId) {
        throw ErroApi(403, 'Só o organizador pode iniciar a liga');
      }
      if (u.first[1] != 'aguardando') {
        throw ErroApi(409, 'A liga já foi iniciada');
      }
      final config = Map<String, dynamic>.from(u.first[2] as Map);

      // Sem completar com IA, a liga fica só com os clubes de humanos.
      if (config['completarComIa'] == false) {
        final ia = await tx.execute(
          Sql.named("SELECT id FROM clube WHERE universo_id = @u "
              "AND controlador = 'ia'"),
          parameters: {'u': ligaId},
        );
        for (final c in ia) {
          await tx.execute(Sql.named('DELETE FROM atleta WHERE clube_id = @c'),
              parameters: {'c': c[0]});
          await tx.execute(Sql.named('DELETE FROM clube WHERE id = @c'),
              parameters: {'c': c[0]});
        }
      }
      final clubes = [
        for (final r in await tx.execute(
            Sql.named(
                'SELECT id FROM clube WHERE universo_id = @u ORDER BY id'),
            parameters: {'u': ligaId}))
          r[0] as int
      ];
      if (clubes.length < 2) {
        throw ErroApi(
            409, 'São necessários pelo menos 2 clubes para iniciar a liga');
      }

      final confrontos = turnoEReturno(clubes);
      final rodadas = confrontos.map((c) => c.rodada).reduce(max);
      final datas = intervalo != null
          ? [
              for (var r = 1; r <= rodadas; r++)
                momento.add(Duration(minutes: intervalo * r))
            ]
          : datasDasRodadas(
              quantidade: rodadas,
              depoisDe: momento,
              diasDaSemana: (config['diasDaSemana'] as List).cast<int>(),
              horario: config['horario'] as String,
            );

      final t = await tx.execute(
        Sql.named('INSERT INTO temporada (universo_id, numero) '
            'VALUES (@u, 1) RETURNING id'),
        parameters: {'u': ligaId},
      );
      final c = await tx.execute(
        Sql.named('INSERT INTO competicao (temporada_id, nome, tipo, rodadas) '
            "VALUES (@t, 'Campeonato da Liga', 'pontos_corridos', @r) "
            'RETURNING id'),
        parameters: {'t': t.first[0], 'r': rodadas},
      );
      final competicaoId = c.first[0] as int;

      for (final clube in clubes) {
        await tx.execute(
          Sql.named('INSERT INTO classificacao (competicao_id, clube_id) '
              'VALUES (@c, @cl)'),
          parameters: {'c': competicaoId, 'cl': clube},
        );
      }
      for (final cf in confrontos) {
        final data = datas[cf.rodada - 1];
        final p = await tx.execute(
          Sql.named('INSERT INTO partida (competicao_id, rodada, mandante_id, '
              'visitante_id, agendada_para, semente) VALUES (@c, @r, @m, @v, '
              '@d, @s) RETURNING id'),
          parameters: {
            'c': competicaoId,
            'r': cf.rodada,
            'm': cf.mandante,
            'v': cf.visitante,
            'd': data,
            's': _aleatorio.nextInt(1 << 31),
          },
        );
        await tx.execute(
          Sql.named('INSERT INTO tarefa (tipo, dados, executar_em) '
              'VALUES (@t, @d::jsonb, @e)'),
          parameters: {
            't': tarefaSimular,
            'd': jsonEncode({'partidaId': p.first[0]}),
            'e': data,
          },
        );
      }
      await tx.execute(
        Sql.named("UPDATE universo SET estado = 'em_andamento' WHERE id = @u"),
        parameters: {'u': ligaId},
      );
      await tx.execute(
        Sql.named(
            'INSERT INTO auditoria (universo_id, usuario_id, acao, dados) '
            "VALUES (@u, @us, 'iniciar_liga', @d::jsonb)"),
        parameters: {
          'u': ligaId,
          'us': usuarioId,
          'd': jsonEncode({
            'clubes': clubes.length,
            'rodadas': rodadas,
            'intervaloMinutos': intervalo,
          }),
        },
      );
      return {
        'competicaoId': competicaoId,
        'clubes': clubes.length,
        'rodadas': rodadas,
        'partidas': confrontos.length,
        'primeiraRodada': datas.first.toIso8601String(),
      };
    });
  }

  // -------------------------------------------------------------------
  // Execução pelo worker
  // -------------------------------------------------------------------

  /// Executor da tarefa `simular_partida`. Idempotente: se a partida já
  /// foi encerrada, não faz nada.
  Future<void> executar(Tarefa tarefa) async {
    final partidaId = tarefa.dados['partidaId'] as int;
    await _banco.runTx((tx) async {
      final r = await tx.execute(
        Sql.named('SELECT competicao_id, mandante_id, visitante_id, estado, '
            'semente FROM partida WHERE id = @id FOR UPDATE'),
        parameters: {'id': partidaId},
      );
      if (r.isEmpty) throw StateError('Partida $partidaId não existe');
      final p = r.first;
      if (p[3] == 'encerrada') return;
      final competicaoId = p[0] as int;
      final mandanteId = p[1] as int;
      final visitanteId = p[2] as int;

      final mandante = await Repositorio.carregarClube(tx, mandanteId);
      final visitante = await Repositorio.carregarClube(tx, visitanteId);
      final tm = await _taticaParaJogo(tx, mandante, mandanteId);
      final tv = await _taticaParaJogo(tx, visitante, visitanteId);

      final sim = SimulacaoPartida(
        mandante: mandante,
        taticaMandante: tm.$1,
        visitante: visitante,
        taticaVisitante: tv.$1,
        semente: p[4] as int,
      )..simularAteOFim();

      var seq = 0;
      for (final e in sim.eventos) {
        await tx.execute(
          Sql.named('INSERT INTO evento_partida '
              '(partida_id, sequencia, minuto, tipo, dados) '
              'VALUES (@p, @s, @m, @t, @d::jsonb)'),
          parameters: {
            'p': partidaId,
            's': seq++,
            'm': e.minuto,
            't': e.tipo.name,
            'd': jsonEncode(e.toJson()),
          },
        );
      }
      final gm = sim.golsMandante, gv = sim.golsVisitante;
      await tx.execute(
        Sql.named(
            "UPDATE partida SET estado = 'encerrada', gols_mandante = @gm, "
            'gols_visitante = @gv, dados = @d::jsonb, encerrada_em = now() '
            'WHERE id = @id'),
        parameters: {
          'id': partidaId,
          'gm': gm,
          'gv': gv,
          'd': jsonEncode({
            'versaoMotor': versaoMotor,
            'taticaMandante': tm.$1.toJson(),
            'taticaVisitante': tv.$1.toJson(),
            'origemTaticaMandante': tm.$2,
            'origemTaticaVisitante': tv.$2,
            'estatisticas': {
              'mandante': sim.estatisticas(Lado.mandante).toJson(),
              'visitante': sim.estatisticas(Lado.visitante).toJson(),
            },
          }),
        },
      );
      await _somarNaClassificacao(tx, competicaoId, mandanteId, gm, gv);
      await _somarNaClassificacao(tx, competicaoId, visitanteId, gv, gm);
    });
  }

  /// Tática usada no jogo: a última salva (do gestor ou da IA). Se ela não
  /// for mais válida (atleta saiu do elenco), a IA escala automaticamente.
  /// Retorna a tática e de onde ela veio.
  Future<(Tatica, String)> _taticaParaJogo(
      Session s, Clube clube, int clubeId) async {
    final v = await _taticas.vigente(s, clubeId);
    try {
      final t = Tatica.fromJson(v);
      final ids = clube.elenco.map((a) => a.id).toSet();
      if (t.titulares.every(ids.contains)) {
        final origem = v['sugerida'] == true
            ? 'sugestao_automatica'
            : (v['autor'] == 'humano' ? 'gestor' : 'ia');
        return (t, origem);
      }
    } on ArgumentError {
      // cai na escalação automática abaixo
    }
    return (escalarAutomaticamente(clube, Formacao.f442), 'ia_substituta');
  }

  Future<void> _somarNaClassificacao(
      Session s, int competicaoId, int clubeId, int pro, int contra) {
    final v = pro > contra ? 1 : 0;
    final e = pro == contra ? 1 : 0;
    final d = pro < contra ? 1 : 0;
    return s.execute(
      Sql.named('''
        UPDATE classificacao SET
          pontos = pontos + @pts, jogos = jogos + 1,
          vitorias = vitorias + @v, empates = empates + @e,
          derrotas = derrotas + @d,
          gols_pro = gols_pro + @pro, gols_contra = gols_contra + @contra
        WHERE competicao_id = @c AND clube_id = @cl
      '''),
      parameters: {
        'pts': 3 * v + e,
        'v': v,
        'e': e,
        'd': d,
        'pro': pro,
        'contra': contra,
        'c': competicaoId,
        'cl': clubeId,
      },
    );
  }

  // -------------------------------------------------------------------
  // Consultas
  // -------------------------------------------------------------------

  Future<int?> _competicaoAtual(int ligaId) async {
    final r = await _banco.execute(
      Sql.named('SELECT c.id FROM competicao c '
          'JOIN temporada t ON t.id = c.temporada_id '
          'WHERE t.universo_id = @u ORDER BY t.numero DESC, c.id LIMIT 1'),
      parameters: {'u': ligaId},
    );
    return r.isEmpty ? null : r.first[0] as int;
  }

  /// Classificação, ordenada por pontos, vitórias, saldo e gols pró.
  Future<List<Map<String, dynamic>>> classificacao(
      int usuarioId, int ligaId) async {
    await _ligas.exigirMembro(usuarioId, ligaId);
    final c = await _competicaoAtual(ligaId);
    if (c == null) return [];
    final r = await _banco.execute(
      Sql.named('''
        SELECT cl.id, cl.nome, k.pontos, k.jogos, k.vitorias, k.empates,
               k.derrotas, k.gols_pro, k.gols_contra, cl.controlador
        FROM classificacao k JOIN clube cl ON cl.id = k.clube_id
        WHERE k.competicao_id = @c
        ORDER BY k.pontos DESC, k.vitorias DESC,
                 (k.gols_pro - k.gols_contra) DESC, k.gols_pro DESC, cl.nome
      '''),
      parameters: {'c': c},
    );
    var pos = 0;
    return [
      for (final x in r)
        {
          'posicao': ++pos,
          'clubeId': x[0],
          'clube': x[1],
          'pontos': x[2],
          'jogos': x[3],
          'vitorias': x[4],
          'empates': x[5],
          'derrotas': x[6],
          'golsPro': x[7],
          'golsContra': x[8],
          'saldo': (x[7] as int) - (x[8] as int),
          'controlador': x[9],
        }
    ];
  }

  /// Calendário com resultados.
  Future<Map<String, dynamic>> calendario(int usuarioId, int ligaId) async {
    await _ligas.exigirMembro(usuarioId, ligaId);
    final c = await _competicaoAtual(ligaId);
    if (c == null) return {'rodadas': 0, 'partidas': []};
    final r = await _banco.execute(
      Sql.named('''
        SELECT p.id, p.rodada, p.agendada_para, p.estado, p.gols_mandante,
               p.gols_visitante, m.id, m.nome, v.id, v.nome, k.rodadas
        FROM partida p
        JOIN clube m ON m.id = p.mandante_id
        JOIN clube v ON v.id = p.visitante_id
        JOIN competicao k ON k.id = p.competicao_id
        WHERE p.competicao_id = @c
        ORDER BY p.rodada, p.id
      '''),
      parameters: {'c': c},
    );
    return {
      'rodadas': r.isEmpty ? 0 : r.first[10],
      'partidas': [
        for (final x in r)
          {
            'id': x[0],
            'rodada': x[1],
            'agendadaPara': (x[2] as DateTime).toUtc().toIso8601String(),
            'estado': x[3],
            'golsMandante': x[4],
            'golsVisitante': x[5],
            'mandanteId': x[6],
            'mandante': x[7],
            'visitanteId': x[8],
            'visitante': x[9],
          }
      ],
    };
  }

  /// Detalhes de uma partida com os lances (só depois de encerrada).
  Future<Map<String, dynamic>> detalhes(int usuarioId, int partidaId) async {
    final r = await _banco.execute(
      Sql.named('''
        SELECT p.id, p.rodada, p.agendada_para, p.estado, p.gols_mandante,
               p.gols_visitante, m.id, m.nome, v.id, v.nome, t.universo_id,
               p.dados
        FROM partida p
        JOIN clube m ON m.id = p.mandante_id
        JOIN clube v ON v.id = p.visitante_id
        JOIN competicao k ON k.id = p.competicao_id
        JOIN temporada t ON t.id = k.temporada_id
        WHERE p.id = @id
      '''),
      parameters: {'id': partidaId},
    );
    if (r.isEmpty) throw ErroApi(404, 'Partida não encontrada');
    final x = r.first;
    await _ligas.exigirMembro(usuarioId, x[10] as int);
    final eventos = x[3] == 'encerrada'
        ? [
            for (final e in await _banco.execute(
                Sql.named('SELECT dados FROM evento_partida '
                    'WHERE partida_id = @p ORDER BY sequencia'),
                parameters: {'p': partidaId}))
              e[0]
          ]
        : [];
    final nomes = <String, String>{};
    if (eventos.isNotEmpty) {
      for (final a in await _banco.execute(
          Sql.named('SELECT id, nome FROM atleta WHERE clube_id IN (@m, @v)'),
          parameters: {'m': x[6], 'v': x[8]})) {
        nomes['${a[0]}'] = a[1] as String;
      }
    }
    final dados = x[11] as Map?;
    return {
      'id': x[0],
      'rodada': x[1],
      'agendadaPara': (x[2] as DateTime).toUtc().toIso8601String(),
      'estado': x[3],
      'golsMandante': x[4],
      'golsVisitante': x[5],
      'mandanteId': x[6],
      'mandante': x[7],
      'visitanteId': x[8],
      'visitante': x[9],
      'estatisticas': dados?['estatisticas'],
      'eventos': eventos,
      'nomesAtletas': nomes,
    };
  }
}

import 'dart:convert';
import 'dart:math';

import 'package:engine/engine.dart';
import 'package:postgres/postgres.dart';

import 'calendario.dart';
import 'fila.dart';
import 'http_util.dart';
import 'inatividade.dart';
import 'ligas.dart';
import 'repositorio.dart';
import 'taticas.dart';

/// Temporadas, calendário, execução das partidas e classificação.
class Partidas {
  /// [esperar] troca a espera entre os minutos de jogo (os testes passam
  /// uma que não espera nada).
  Partidas(this._banco, this._ligas,
      {Future<void> Function(Duration espera)? esperar, this.antesDeContar})
      : _taticas = Taticas(_banco),
        _inatividade = Inatividade(_banco),
        _esperar = esperar ?? ((d) => Future<void>.delayed(d));

  final Pool<void> _banco;
  final Ligas _ligas;
  final Taticas _taticas;
  final Inatividade _inatividade;
  final Future<void> Function(Duration) _esperar;

  /// Só para testes: chamada no apito final, entre gravar o resultado e
  /// contar quantas partidas faltam na temporada.
  final Future<void> Function()? antesDeContar;
  static final _aleatorio = Random.secure();

  /// Tipo de tarefa da fila que simula uma partida.
  static const tarefaSimular = 'simular_partida';

  /// Tipo de tarefa da fila que encerra a temporada e cria a próxima.
  static const tarefaVirarTemporada = 'virar_temporada';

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

      final nova = await criarTemporada(
        tx,
        ligaId: ligaId,
        numero: 1,
        clubes: clubes,
        config: config,
        depoisDe: momento,
        intervaloMinutos: intervalo,
      );
      final competicaoId = nova['competicaoId'] as int;
      final rodadas = nova['rodadas'] as int;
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
        'partidas': nova['partidas'],
        'primeiraRodada': nova['primeiraRodada'],
      };
    });
  }

  /// Cria a temporada [numero] com turno e returno entre [clubes], a
  /// classificação zerada, as partidas e as tarefas do worker. Usada no
  /// início da liga e na virada de temporada.
  Future<Map<String, dynamic>> criarTemporada(
    Session tx, {
    required int ligaId,
    required int numero,
    required List<int> clubes,
    required Map<String, dynamic> config,
    required DateTime depoisDe,
    int? intervaloMinutos,
  }) async {
    final intervalo = intervaloMinutos;
    final confrontos = turnoEReturno(clubes);
    final rodadas = confrontos.map((c) => c.rodada).reduce(max);
    final datas = intervalo != null
        ? [
            for (var r = 1; r <= rodadas; r++)
              depoisDe.add(Duration(minutes: intervalo * r))
          ]
        : datasDasRodadas(
            quantidade: rodadas,
            depoisDe: depoisDe,
            diasDaSemana: (config['diasDaSemana'] as List).cast<int>(),
            horario: config['horario'] as String,
          );

    // No modo de teste a partida cabe no intervalo (no máximo 80% dele),
    // para uma rodada terminar antes da próxima começar.
    final duracaoConfig = ((config['duracaoPartidaMinutos'] as int?) ??
            Ligas.duracaoPartidaPadrao) *
        60;
    final duracaoSegundos = intervalo == null
        ? duracaoConfig
        : min(duracaoConfig, (intervalo * 60 * 0.8).floor());

    final t = await tx.execute(
      Sql.named('INSERT INTO temporada (universo_id, numero) '
          'VALUES (@u, @n) RETURNING id'),
      parameters: {'u': ligaId, 'n': numero},
    );
    final c = await tx.execute(
      Sql.named('INSERT INTO competicao (temporada_id, nome, tipo, rodadas, '
          'intervalo_minutos, duracao_segundos) '
          "VALUES (@t, 'Campeonato da Liga', 'pontos_corridos', @r, @i, @ds) "
          'RETURNING id'),
      parameters: {
        't': t.first[0],
        'r': rodadas,
        'i': intervalo,
        'ds': duracaoSegundos,
      },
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
            'visitante_id, agendada_para, semente, duracao_segundos) '
            'VALUES (@c, @r, @m, @v, @d, @s, @ds) RETURNING id'),
        parameters: {
          'c': competicaoId,
          'r': cf.rodada,
          'm': cf.mandante,
          'v': cf.visitante,
          'd': data,
          's': _aleatorio.nextInt(1 << 31),
          'ds': duracaoSegundos,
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
    return {
      'temporadaId': t.first[0],
      'competicaoId': competicaoId,
      'rodadas': rodadas,
      'partidas': confrontos.length,
      'primeiraRodada': datas.first.toIso8601String(),
    };
  }

  // -------------------------------------------------------------------
  // Execução pelo worker
  // -------------------------------------------------------------------

  /// Executor da tarefa `simular_partida`: joga a partida ao vivo, um
  /// minuto de jogo a cada `duracao_segundos / 90` segundos.
  ///
  /// Cada minuto é gravado numa transação própria: intervenções aplicadas,
  /// lances, placar parcial e situação dos times. Se o worker cair no meio,
  /// a tarefa volta para a fila e a partida continua de onde parou; o
  /// começo é refeito a partir da semente e das intervenções aplicadas, o
  /// que dá sempre o mesmo resultado. Se a partida já terminou, não faz nada.
  ///
  /// [esperar] existe para os testes; é chamada antes de cada minuto.
  Future<void> executar(
    Tarefa tarefa, {
    Future<void> Function(Duration espera)? esperar,
  }) async {
    final partidaId = tarefa.dados['partidaId'] as int;
    final espera = esperar ?? _esperar;
    final jogo = await _prepararAoVivo(partidaId);
    if (jogo == null) return;
    final sim = jogo.sim;
    final porMinuto = Duration(
        milliseconds: (jogo.duracaoSegundos * 1000 / sim.duracao).round());

    while (!sim.terminou) {
      await espera(porMinuto);
      await _banco.runTx((tx) async {
        final antes = sim.eventos.length;
        final pendentes = await tx.execute(
          Sql.named('SELECT id, lado, dados FROM intervencao_partida '
              "WHERE partida_id = @p AND estado = 'pendente' "
              'ORDER BY id FOR UPDATE'),
          parameters: {'p': partidaId},
        );
        for (final i in pendentes) {
          String? motivo;
          try {
            sim.intervir(
              Lado.values.byName(i[1] as String),
              Intervencao.fromJson(Map<String, dynamic>.from(i[2] as Map)),
            );
          } on ArgumentError catch (e) {
            motivo = '${e.message}';
          }
          await tx.execute(
            Sql.named('UPDATE intervencao_partida SET estado = @e, '
                'minuto_aplicada = @m, motivo = @mo WHERE id = @id'),
            parameters: {
              'id': i[0],
              'e': motivo == null ? 'aplicada' : 'recusada',
              'm': motivo == null ? sim.minuto : null,
              'mo': motivo,
            },
          );
        }
        // A IA decide pelos clubes que ela comanda nesta partida. As
        // decisões ficam gravadas como intervenções, para o replay.
        for (final lado in jogo.ladosDaIa) {
          for (final d in decisoesDaIa(sim, lado)) {
            try {
              sim.intervir(lado, d);
            } on ArgumentError {
              continue;
            }
            await tx.execute(
              Sql.named('INSERT INTO intervencao_partida (partida_id, '
                  'clube_id, lado, dados, estado, minuto_aplicada, autor) '
                  "VALUES (@p, @c, @l, @d::jsonb, 'aplicada', @m, 'ia')"),
              parameters: {
                'p': partidaId,
                'c': lado == Lado.mandante ? jogo.mandanteId : jogo.visitanteId,
                'l': lado.name,
                'd': jsonEncode(d.toJson()),
                'm': sim.minuto,
              },
            );
          }
        }
        sim.proximoMinuto();
        await _gravarEventos(tx, partidaId, sim.eventos, antes);
        await tx.execute(
          Sql.named('UPDATE partida SET minuto_atual = @m, '
              'gols_mandante = @gm, gols_visitante = @gv, '
              'situacao = @s::jsonb WHERE id = @id'),
          parameters: {
            'id': partidaId,
            'm': sim.minuto,
            'gm': sim.golsMandante,
            'gv': sim.golsVisitante,
            's': jsonEncode(_situacao(sim)),
          },
        );
        // Sinal de vida: mostra que a tarefa não foi abandonada.
        await tx.execute(
          Sql.named('UPDATE tarefa SET reservada_em = now() WHERE id = @id'),
          parameters: {'id': tarefa.id},
        );
      });
    }
    await _encerrar(partidaId, jogo);
  }

  /// Põe a partida ao vivo (ou retoma, se já estava) e devolve a simulação
  /// no ponto em que ela parou. Devolve `null` se já foi encerrada.
  Future<_Jogo?> _prepararAoVivo(int partidaId) => _banco.runTx((tx) async {
        final r = await tx.execute(
          Sql.named('SELECT competicao_id, mandante_id, visitante_id, estado, '
              'semente, dados, minuto_atual, duracao_segundos, '
              'agendada_para FROM partida WHERE id = @id FOR UPDATE'),
          parameters: {'id': partidaId},
        );
        if (r.isEmpty) throw StateError('Partida $partidaId não existe');
        final p = r.first;
        if (p[3] == 'encerrada') return null;
        final mandanteId = p[1] as int;
        final visitanteId = p[2] as int;
        // Os clubes são lidos do banco no apito inicial e guardados na
        // partida: a retomada e o replay usam esse retrato, mesmo que os
        // atletas evoluam depois (virada de temporada).
        final dadosAntigos =
            p[5] == null ? null : Map<String, dynamic>.from(p[5] as Map);
        Future<Clube> clube(String chave, int id) async =>
            dadosAntigos?[chave] is Map
                ? Clube.fromJson(
                    Map<String, dynamic>.from(dadosAntigos![chave] as Map))
                : await Repositorio.carregarClube(tx, id);
        final mandante = await clube('clubeMandante', mandanteId);
        final visitante = await clube('clubeVisitante', visitanteId);

        final Tatica tm, tv;
        final bool iaM, iaV;
        if (p[3] == 'agendada') {
          final (t1, o1) = await _taticaParaJogo(tx, mandante, mandanteId);
          final (t2, o2) = await _taticaParaJogo(tx, visitante, visitanteId);
          (tm, tv) = (t1, t2);
          Future<bool> ia(int clubeId) => _inatividade.iaNoComando(tx,
              clubeId: clubeId,
              competicaoId: p[0] as int,
              agendadaPara: p[8] as DateTime);
          iaM = await ia(mandanteId);
          iaV = await ia(visitanteId);
          await tx.execute(
            Sql.named("UPDATE partida SET estado = 'ao_vivo', "
                'iniciada_em = now(), minuto_atual = 0, dados = @d::jsonb '
                'WHERE id = @id'),
            parameters: {
              'id': partidaId,
              'd': jsonEncode({
                'versaoMotor': versaoMotor,
                'taticaMandante': tm.toJson(),
                'taticaVisitante': tv.toJson(),
                'origemTaticaMandante': o1,
                'origemTaticaVisitante': o2,
                'iaMandante': iaM,
                'iaVisitante': iaV,
                'clubeMandante': mandante.toJson(),
                'clubeVisitante': visitante.toJson(),
              }),
            },
          );
        } else {
          final dados = Map<String, dynamic>.from(p[5] as Map);
          tm = Tatica.fromJson(
              Map<String, dynamic>.from(dados['taticaMandante'] as Map));
          tv = Tatica.fromJson(
              Map<String, dynamic>.from(dados['taticaVisitante'] as Map));
          iaM = dados['iaMandante'] == true;
          iaV = dados['iaVisitante'] == true;
        }

        final sim = SimulacaoPartida(
          mandante: mandante,
          taticaMandante: tm,
          visitante: visitante,
          taticaVisitante: tv,
          semente: p[4] as int,
        );
        // Refaz os minutos já jogados (retomada depois de uma queda).
        final aplicadas = await tx.execute(
          Sql.named('SELECT lado, dados, minuto_aplicada '
              'FROM intervencao_partida '
              "WHERE partida_id = @p AND estado = 'aplicada' "
              'ORDER BY minuto_aplicada, id'),
          parameters: {'p': partidaId},
        );
        var k = 0;
        final minutoAtual = p[6] as int;
        while (sim.minuto < minutoAtual) {
          while (k < aplicadas.length && aplicadas[k][2] == sim.minuto) {
            sim.intervir(
              Lado.values.byName(aplicadas[k][0] as String),
              Intervencao.fromJson(
                  Map<String, dynamic>.from(aplicadas[k][1] as Map)),
            );
            k++;
          }
          sim.proximoMinuto();
        }
        await _gravarEventos(tx, partidaId, sim.eventos, 0);
        await tx.execute(
          Sql.named('UPDATE partida SET situacao = @s::jsonb WHERE id = @id'),
          parameters: {'id': partidaId, 's': jsonEncode(_situacao(sim))},
        );
        return _Jogo(
          sim: sim,
          competicaoId: p[0] as int,
          mandanteId: mandanteId,
          visitanteId: visitanteId,
          duracaoSegundos: p[7] as int,
          ladosDaIa: [if (iaM) Lado.mandante, if (iaV) Lado.visitante],
        );
      });

  /// Apito final: grava estatísticas e soma na classificação, uma vez só.
  Future<void> _encerrar(int partidaId, _Jogo jogo) => _banco.runTx((tx) async {
        // Trava a competição: duas partidas da última rodada terminando ao
        // mesmo tempo não podem ambas achar que ainda falta a outra.
        await tx.execute(
          Sql.named('SELECT 1 FROM competicao WHERE id = @c FOR UPDATE'),
          parameters: {'c': jogo.competicaoId},
        );
        final sim = jogo.sim;
        final gm = sim.golsMandante, gv = sim.golsVisitante;
        final r = await tx.execute(
          Sql.named(
              "UPDATE partida SET estado = 'encerrada', gols_mandante = @gm, "
              'gols_visitante = @gv, encerrada_em = now(), '
              'situacao = @s::jsonb, '
              "dados = dados || jsonb_build_object('estatisticas', @e::jsonb) "
              "WHERE id = @id AND estado = 'ao_vivo'"),
          parameters: {
            'id': partidaId,
            'gm': gm,
            'gv': gv,
            's': jsonEncode(_situacao(sim)),
            'e': jsonEncode({
              'mandante': sim.estatisticas(Lado.mandante).toJson(),
              'visitante': sim.estatisticas(Lado.visitante).toJson(),
            }),
          },
        );
        if (r.affectedRows == 0) return;
        await _somarNaClassificacao(
            tx, jogo.competicaoId, jogo.mandanteId, gm, gv);
        await _somarNaClassificacao(
            tx, jogo.competicaoId, jogo.visitanteId, gv, gm);
        // Última partida da temporada: agenda a virada.
        await antesDeContar?.call();
        final faltam = await tx.execute(
          Sql.named('SELECT count(*) FROM partida WHERE competicao_id = @c '
              "AND estado <> 'encerrada'"),
          parameters: {'c': jogo.competicaoId},
        );
        if (faltam.first[0] == 0) {
          await tx.execute(
            Sql.named(
                'INSERT INTO tarefa (tipo, dados) VALUES (@t, @d::jsonb)'),
            parameters: {
              't': tarefaVirarTemporada,
              'd': jsonEncode({'competicaoId': jogo.competicaoId}),
            },
          );
        }
      });

  /// Grava os lances a partir de [desde]. Lances já gravados são ignorados.
  Future<void> _gravarEventos(
      Session tx, int partidaId, List<Evento> eventos, int desde) async {
    for (var i = desde; i < eventos.length; i++) {
      final e = eventos[i];
      await tx.execute(
        Sql.named('INSERT INTO evento_partida '
            '(partida_id, sequencia, minuto, tipo, dados) '
            'VALUES (@p, @s, @m, @t, @d::jsonb) ON CONFLICT DO NOTHING'),
        parameters: {
          'p': partidaId,
          's': i,
          'm': e.minuto,
          't': e.tipo.name,
          'd': jsonEncode(e.toJson()),
        },
      );
    }
  }

  static Map<String, dynamic> _situacao(SimulacaoPartida sim) => {
        'minuto': sim.minuto,
        'posse': sim.posse?.name,
        'mandante': sim.situacao(Lado.mandante),
        'visitante': sim.situacao(Lado.visitante),
      };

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

  /// Competição da temporada [temporada] (ou da atual, se `null`).
  Future<int?> _competicaoAtual(int ligaId, {int? temporada}) async {
    final r = await _banco.execute(
      Sql.named('SELECT c.id FROM competicao c '
          'JOIN temporada t ON t.id = c.temporada_id '
          'WHERE t.universo_id = @u AND (@n::int IS NULL OR t.numero = @n) '
          'ORDER BY t.numero DESC, c.id LIMIT 1'),
      parameters: {'u': ligaId, 'n': temporada},
    );
    return r.isEmpty ? null : r.first[0] as int;
  }

  /// Temporadas da liga, da mais recente para a mais antiga, com o campeão
  /// das que já terminaram.
  Future<List<Map<String, dynamic>>> temporadas(
      int usuarioId, int ligaId) async {
    await _ligas.exigirMembro(usuarioId, ligaId);
    final r = await _banco.execute(
      Sql.named('SELECT numero, estado, dados, iniciada_em, encerrada_em '
          'FROM temporada WHERE universo_id = @u ORDER BY numero DESC'),
      parameters: {'u': ligaId},
    );
    return [
      for (final t in r)
        {
          'numero': t[0],
          'estado': t[1],
          'campeao': (t[2] as Map?)?['campeao'],
          'iniciadaEm': (t[3] as DateTime).toUtc().toIso8601String(),
          'encerradaEm': (t[4] as DateTime?)?.toUtc().toIso8601String(),
        }
    ];
  }

  /// Classificação, ordenada por pontos, vitórias, saldo e gols pró.
  Future<List<Map<String, dynamic>>> classificacao(int usuarioId, int ligaId,
      {int? temporada}) async {
    await _ligas.exigirMembro(usuarioId, ligaId);
    final c = await _competicaoAtual(ligaId, temporada: temporada);
    if (c == null) return [];
    return tabela(_banco, c);
  }

  /// Tabela de uma competição, já ordenada.
  static Future<List<Map<String, dynamic>>> tabela(
      Session s, int competicaoId) async {
    final c = competicaoId;
    final r = await s.execute(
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
  Future<Map<String, dynamic>> calendario(int usuarioId, int ligaId,
      {int? temporada}) async {
    await _ligas.exigirMembro(usuarioId, ligaId);
    final c = await _competicaoAtual(ligaId, temporada: temporada);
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

  // -------------------------------------------------------------------
  // Ao vivo
  // -------------------------------------------------------------------

  /// O gestor pede uma substituição ou mudança tática durante o jogo. O
  /// pedido fica pendente e o worker aplica no minuto seguinte (ou recusa,
  /// com o motivo, se não for possível).
  Future<Map<String, dynamic>> intervir(
      int usuarioId, int partidaId, Map<String, dynamic> d) async {
    final Intervencao intervencao;
    try {
      intervencao = Intervencao.fromJson(d);
    } on ArgumentError {
      throw ErroApi(
          400,
          'Pedido inválido: informe uma substituição (sai, entra) ou uma '
          'mudança de formação, estilo ou pressão');
    }
    final r = await _banco.execute(
      Sql.named('''
        SELECT p.estado, pa.clube_id,
          CASE WHEN pa.clube_id = p.mandante_id THEN 'mandante'
               ELSE 'visitante' END
        FROM partida p
        JOIN participacao pa ON pa.clube_id IN (p.mandante_id, p.visitante_id)
          AND pa.usuario_id = @u AND pa.estado <> 'abandonou'
        WHERE p.id = @p
      '''),
      parameters: {'p': partidaId, 'u': usuarioId},
    );
    if (r.isEmpty) {
      throw ErroApi(403, 'Só o gestor de um dos clubes pode mexer no time');
    }
    if (r.first[0] != 'ao_vivo') {
      throw ErroApi(409, 'A partida não está em andamento');
    }
    final ins = await _banco.execute(
      Sql.named('INSERT INTO intervencao_partida '
          '(partida_id, clube_id, usuario_id, lado, dados) '
          'VALUES (@p, @c, @u, @l, @d::jsonb) RETURNING id'),
      parameters: {
        'p': partidaId,
        'c': r.first[1],
        'u': usuarioId,
        'l': r.first[2],
        'd': jsonEncode(intervencao.toJson()),
      },
    );
    return {'id': ins.first[0], 'estado': 'pendente', 'lado': r.first[2]};
  }

  /// Retrato da partida para quem acompanha: placar, minuto, situação dos
  /// times, lances a partir da sequência [desde] e os pedidos do próprio
  /// gestor. Com [desde] = 0 traz também os nomes dos atletas.
  Future<Map<String, dynamic>> aoVivo(int usuarioId, int partidaId,
      {int desde = 0}) async {
    final r = await _banco.execute(
      Sql.named('''
        SELECT p.estado, p.minuto_atual, p.gols_mandante, p.gols_visitante,
               m.id, m.nome, v.id, v.nome, t.universo_id, p.situacao,
               p.agendada_para, p.duracao_segundos, p.rodada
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
    await _ligas.exigirMembro(usuarioId, x[8] as int);
    final meuClube = await _banco.execute(
      Sql.named('SELECT clube_id FROM participacao WHERE usuario_id = @u '
          "AND clube_id IN (@m, @v) AND estado <> 'abandonou'"),
      parameters: {'u': usuarioId, 'm': x[4], 'v': x[6]},
    );
    final meuLado = meuClube.isEmpty
        ? null
        : (meuClube.first[0] == x[4] ? 'mandante' : 'visitante');
    final eventos = await _banco.execute(
      Sql.named('SELECT sequencia, dados FROM evento_partida '
          'WHERE partida_id = @p AND sequencia >= @d ORDER BY sequencia'),
      parameters: {'p': partidaId, 'd': desde},
    );
    final pedidos = meuClube.isEmpty
        ? const <ResultRow>[]
        : await _banco.execute(
            Sql.named('SELECT id, dados, estado, minuto_aplicada, motivo '
                'FROM intervencao_partida '
                'WHERE partida_id = @p AND clube_id = @c '
                "AND autor = 'gestor' ORDER BY id"),
            parameters: {'p': partidaId, 'c': meuClube.first[0]},
          );
    final nomes = <String, String>{};
    final posicoes = <String, String>{};
    if (desde == 0) {
      for (final a in await _banco.execute(
          Sql.named('SELECT id, nome, posicao FROM atleta '
              'WHERE clube_id IN (@m, @v)'),
          parameters: {'m': x[4], 'v': x[6]})) {
        nomes['${a[0]}'] = a[1] as String;
        posicoes['${a[0]}'] = a[2] as String;
      }
    }
    return {
      'id': partidaId,
      'rodada': x[12],
      'estado': x[0],
      'minuto': x[1],
      'golsMandante': x[2] ?? 0,
      'golsVisitante': x[3] ?? 0,
      'mandanteId': x[4],
      'mandante': x[5],
      'visitanteId': x[6],
      'visitante': x[7],
      'agendadaPara': (x[10] as DateTime).toUtc().toIso8601String(),
      'duracaoSegundos': x[11],
      'situacao': x[9],
      'meuLado': meuLado,
      'eventos': [
        for (final e in eventos)
          {...Map<String, dynamic>.from(e[1] as Map), 'sequencia': e[0]}
      ],
      'proximaSequencia':
          eventos.isEmpty ? desde : (eventos.last[0] as int) + 1,
      'meusPedidos': [
        for (final p in pedidos)
          {
            'id': p[0],
            'pedido': p[1],
            'estado': p[2],
            'minutoAplicada': p[3],
            'motivo': p[4],
          }
      ],
      if (desde == 0) 'nomesAtletas': nomes,
      if (desde == 0) 'posicoesAtletas': posicoes,
    };
  }
}

/// Partida em andamento no worker.
class _Jogo {
  _Jogo({
    required this.sim,
    required this.competicaoId,
    required this.mandanteId,
    required this.visitanteId,
    required this.duracaoSegundos,
    required this.ladosDaIa,
  });
  final SimulacaoPartida sim;
  final int competicaoId;
  final int mandanteId;
  final int visitanteId;
  final int duracaoSegundos;

  /// Lados que a IA comanda nesta partida (clube sem gestor ou ausente).
  final List<Lado> ladosDaIa;
}

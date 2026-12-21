import 'dart:convert';

import 'package:postgres/postgres.dart';

/// Gestor ausente.
///
/// Regra decidida pelo Telmo: se o gestor fica sem entrar no app durante
/// 25% das rodadas da temporada, seguidas, a IA assume o clube. Quando ele
/// volta, retoma o clube e recebe um aviso do que aconteceu. A vaga não é
/// oferecida a outra pessoa.
class Inatividade {
  Inatividade(this._banco);

  final Pool<void> _banco;

  /// Fração da temporada sem entrar que faz a IA assumir.
  static const fracaoAusencia = 0.25;

  /// Quantas rodadas seguidas sem entrar fazem a IA assumir, numa
  /// temporada de [rodadas] rodadas (arredonda para cima, mínimo 1).
  static int limiteDeRodadas(int rodadas) =>
      (rodadas * fracaoAusencia).ceil().clamp(1, rodadas);

  /// Chamado a cada pedido autenticado: o gestor "entrou no app".
  /// Se a IA estava no comando de algum clube dele, devolve o clube.
  Future<void> registrarAtividade(int usuarioId) async {
    await _banco.execute(
      Sql.named('UPDATE participacao SET ultima_atividade = now() '
          "WHERE usuario_id = @u AND estado = 'ativo' "
          "AND ultima_atividade < now() - interval '30 seconds'"),
      parameters: {'u': usuarioId},
    );
    final ausentes = await _banco.execute(
      Sql.named("SELECT 1 FROM participacao WHERE usuario_id = @u "
          "AND estado = 'ausente' LIMIT 1"),
      parameters: {'u': usuarioId},
    );
    if (ausentes.isEmpty) return;
    await _banco.runTx((tx) async {
      final r = await tx.execute(
        Sql.named('SELECT universo_id, clube_id, ia_assumiu_em '
            "FROM participacao WHERE usuario_id = @u AND estado = 'ausente' "
            'FOR UPDATE'),
        parameters: {'u': usuarioId},
      );
      for (final p in r) {
        final clubeId = p[1] as int;
        final jogos = await tx.execute(
          Sql.named('''
            SELECT
              count(*) FILTER (WHERE (mandante_id = @c AND gols_mandante > gols_visitante)
                OR (visitante_id = @c AND gols_visitante > gols_mandante)),
              count(*) FILTER (WHERE gols_mandante = gols_visitante),
              count(*)
            FROM partida
            WHERE (mandante_id = @c OR visitante_id = @c)
              AND estado = 'encerrada' AND agendada_para >= @desde
          '''),
          parameters: {'c': clubeId, 'desde': p[2]},
        );
        final v = jogos.first[0] as int;
        final e = jogos.first[1] as int;
        final total = jogos.first[2] as int;
        final aviso = total == 0
            ? 'Você ficou um tempo fora e a IA assumiu seu clube, mas ainda '
                'não houve jogo. O comando voltou para você.'
            : 'Enquanto você esteve fora, a IA comandou seu clube em $total '
                '${total == 1 ? 'partida' : 'partidas'}: $v '
                '${v == 1 ? 'vitória' : 'vitórias'}, $e '
                '${e == 1 ? 'empate' : 'empates'} e ${total - v - e} '
                '${total - v - e == 1 ? 'derrota' : 'derrotas'}. '
                'O comando voltou para você.';
        await tx.execute(
          Sql.named("UPDATE participacao SET estado = 'ativo', "
              'ultima_atividade = now(), ia_assumiu_em = NULL, aviso = @a '
              'WHERE universo_id = @un AND usuario_id = @u '
              "AND estado <> 'abandonou'"),
          parameters: {'a': aviso, 'un': p[0], 'u': usuarioId},
        );
        await _auditar(tx, p[0] as int, usuarioId, 'gestor_voltou',
            {'clubeId': clubeId, 'partidasComIa': total});
      }
    });
  }

  /// Decide, no início de uma partida, se a IA comanda o clube nela.
  ///
  /// Clube sem gestor: sempre a IA. Gestor já ausente: a IA. Gestor ativo
  /// que ficou [limiteDeRodadas] rodadas seguidas sem entrar (rodadas da
  /// liga agendadas depois do último acesso e antes desta partida): vira
  /// ausente agora e a IA assume.
  Future<bool> iaNoComando(
    Session tx, {
    required int clubeId,
    required int competicaoId,
    required DateTime agendadaPara,
  }) async {
    final r = await tx.execute(
      Sql.named('SELECT universo_id, usuario_id, estado, ultima_atividade '
          'FROM participacao WHERE clube_id = @c '
          "AND estado <> 'abandonou' FOR UPDATE"),
      parameters: {'c': clubeId},
    );
    if (r.isEmpty) return true;
    final p = r.first;
    if (p[2] == 'ausente') return true;
    final rodadas = (await tx.execute(
      Sql.named('SELECT rodadas FROM competicao WHERE id = @c'),
      parameters: {'c': competicaoId},
    ))
        .first[0] as int;
    final perdidas = (await tx.execute(
      Sql.named('''
        SELECT count(DISTINCT (p.competicao_id, p.rodada))
        FROM partida p
        JOIN competicao k ON k.id = p.competicao_id
        JOIN temporada t ON t.id = k.temporada_id
        WHERE t.universo_id = @u
          AND p.agendada_para > @ultima AND p.agendada_para < @agora
      '''),
      parameters: {'u': p[0], 'ultima': p[3], 'agora': agendadaPara},
    ))
        .first[0] as int;
    final limite = limiteDeRodadas(rodadas);
    if (perdidas < limite) return false;
    await tx.execute(
      Sql.named("UPDATE participacao SET estado = 'ausente', "
          'ia_assumiu_em = @agora '
          'WHERE universo_id = @un AND usuario_id = @u '
          "AND estado <> 'abandonou'"),
      parameters: {'agora': agendadaPara, 'un': p[0], 'u': p[1]},
    );
    await _auditar(tx, p[0] as int, p[1] as int, 'ia_assumiu',
        {'clubeId': clubeId, 'rodadasSemEntrar': perdidas, 'limite': limite});
    return true;
  }

  Future<void> _auditar(Session tx, int universoId, int usuarioId, String acao,
          Map<String, dynamic> dados) =>
      tx.execute(
        Sql.named(
            'INSERT INTO auditoria (universo_id, usuario_id, acao, dados) '
            'VALUES (@u, @us, @a, @d::jsonb)'),
        parameters: {
          'u': universoId,
          'us': usuarioId,
          'a': acao,
          'd': jsonEncode(dados),
        },
      );
}

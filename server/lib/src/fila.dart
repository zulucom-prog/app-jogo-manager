import 'dart:convert';

import 'package:postgres/postgres.dart';

/// Uma tarefa agendada (por exemplo: "simular a partida 123 às 21h").
class Tarefa {
  Tarefa({
    required this.id,
    required this.tipo,
    required this.dados,
    required this.tentativas,
  });

  final int id;
  final String tipo;
  final Map<String, dynamic> dados;
  final int tentativas;
}

/// Fila de tarefas guardada no PostgreSQL.
///
/// A garantia principal é que cada tarefa é executada por um único worker,
/// mesmo com vários workers rodando: `FOR UPDATE SKIP LOCKED` faz cada
/// worker pular as linhas que outro já reservou.
class Fila {
  Fila(this._banco);

  final Pool<void> _banco;

  /// Coloca uma tarefa na fila para rodar a partir de [executarEm].
  Future<int> enfileirar(
    String tipo,
    Map<String, dynamic> dados, {
    DateTime? executarEm,
  }) async {
    final r = await _banco.execute(
      Sql.named('''
        INSERT INTO tarefa (tipo, dados, executar_em)
        VALUES (@tipo, @dados::jsonb, @executar_em)
        RETURNING id
      '''),
      parameters: {
        'tipo': tipo,
        'dados': jsonEncode(dados),
        'executar_em': (executarEm ?? DateTime.now()).toUtc(),
      },
    );
    return r.first[0] as int;
  }

  /// Reserva a próxima tarefa vencida, ou devolve `null` se não houver.
  Future<Tarefa?> reservar(String workerId) async {
    final r = await _banco.execute(
      Sql.named('''
        UPDATE tarefa SET
          estado = 'executando',
          reservada_por = @worker,
          reservada_em = now(),
          tentativas = tentativas + 1
        WHERE id = (
          SELECT id FROM tarefa
          WHERE estado = 'pendente' AND executar_em <= now()
          ORDER BY executar_em, id
          FOR UPDATE SKIP LOCKED
          LIMIT 1
        )
        RETURNING id, tipo, dados, tentativas
      '''),
      parameters: {'worker': workerId},
    );
    if (r.isEmpty) return null;
    final linha = r.first.toColumnMap();
    final dados = linha['dados'];
    return Tarefa(
      id: linha['id'] as int,
      tipo: linha['tipo'] as String,
      dados: dados is String
          ? jsonDecode(dados) as Map<String, dynamic>
          : Map<String, dynamic>.from(dados as Map),
      tentativas: linha['tentativas'] as int,
    );
  }

  /// Marca a tarefa como concluída.
  Future<void> concluir(int id) => _banco.execute(
        Sql.named(
            "UPDATE tarefa SET estado = 'concluida', concluida_em = now() WHERE id = @id"),
        parameters: {'id': id},
      );

  /// Marca a tarefa como falha, guardando o erro para auditoria.
  Future<void> falhar(int id, String erro) => _banco.execute(
        Sql.named(
            "UPDATE tarefa SET estado = 'falhou', erro = @erro WHERE id = @id"),
        parameters: {'id': id, 'erro': erro},
      );

  /// Devolve para a fila as tarefas em execução que não dão sinal de vida
  /// há mais de [limite] (o worker que as pegou caiu). Retorna quantas.
  ///
  /// Tarefas longas, como uma partida ao vivo, atualizam `reservada_em` a
  /// cada passo para não serem confundidas com abandonadas.
  Future<int> recuperarAbandonadas(Duration limite) async {
    final r = await _banco.execute(
      Sql.named("UPDATE tarefa SET estado = 'pendente', reservada_por = NULL "
          "WHERE estado = 'executando' "
          'AND reservada_em < now() - make_interval(secs => @s)'),
      parameters: {'s': limite.inMilliseconds / 1000},
    );
    return r.affectedRows;
  }
}

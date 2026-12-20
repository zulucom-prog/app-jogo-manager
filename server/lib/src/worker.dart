import 'dart:async';

import 'fila.dart';

/// Função que executa um tipo de tarefa.
typedef Executor = Future<void> Function(Tarefa tarefa);

/// Processo que fica buscando tarefas vencidas na fila e executando.
///
/// Na etapa 0 só existe o tipo `ping`, usado para provar que o worker
/// está vivo. Os tipos `simular_partida` e `virar_temporada` chegam nas
/// etapas 4 e 6.
class Worker {
  Worker(this.fila, this.id, {Map<String, Executor>? executores})
      : executores = executores ?? {'ping': _ping};

  final Fila fila;
  final String id;
  final Map<String, Executor> executores;

  /// Executa no máximo uma tarefa. Retorna `true` se executou alguma.
  Future<bool> executarUma() async {
    final tarefa = await fila.reservar(id);
    if (tarefa == null) return false;
    final executor = executores[tarefa.tipo];
    if (executor == null) {
      await fila.falhar(
          tarefa.id, 'Tipo de tarefa desconhecido: ${tarefa.tipo}');
      return true;
    }
    try {
      await executor(tarefa);
      await fila.concluir(tarefa.id);
    } catch (e) {
      await fila.falhar(tarefa.id, e.toString());
    }
    return true;
  }

  /// Laço principal: executa tudo que estiver vencido e depois espera.
  Future<void> rodar({
    Duration intervalo = const Duration(seconds: 1),
    bool Function()? parar,
  }) async {
    while (!(parar?.call() ?? false)) {
      final executou = await executarUma();
      if (!executou) await Future<void>.delayed(intervalo);
    }
  }

  static Future<void> _ping(Tarefa t) async {
    print('[worker] ping recebido: ${t.dados}');
  }
}

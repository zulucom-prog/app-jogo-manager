import 'dart:async';

import 'fila.dart';

/// Função que executa um tipo de tarefa.
typedef Executor = Future<void> Function(Tarefa tarefa);

/// Processo que fica buscando tarefas vencidas na fila e executando.
///
/// Tipos atuais: `ping` (prova de vida) e `simular_partida` (etapa 4,
/// ao vivo desde a etapa 5).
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
    await _executar(tarefa);
    return true;
  }

  Future<void> _executar(Tarefa tarefa) async {
    final executor = executores[tarefa.tipo];
    if (executor == null) {
      await fila.falhar(
          tarefa.id, 'Tipo de tarefa desconhecido: ${tarefa.tipo}');
      return;
    }
    try {
      await executor(tarefa);
      await fila.concluir(tarefa.id);
    } catch (e) {
      await fila.falhar(tarefa.id, e.toString());
    }
  }

  /// Laço principal: executa tudo que estiver vencido e depois espera.
  ///
  /// Até [simultaneas] tarefas rodam ao mesmo tempo, porque uma partida ao
  /// vivo leva minutos e todas as partidas de uma rodada começam juntas.
  /// De tempos em tempos devolve à fila as tarefas de workers que caíram.
  Future<void> rodar({
    Duration intervalo = const Duration(seconds: 1),
    int simultaneas = 64,
    Duration limiteSemSinal = const Duration(minutes: 2),
    bool Function()? parar,
  }) async {
    var emAndamento = 0;
    var ultimaRecuperacao = DateTime.fromMillisecondsSinceEpoch(0);
    while (!(parar?.call() ?? false)) {
      if (DateTime.now().difference(ultimaRecuperacao) > intervalo * 30) {
        ultimaRecuperacao = DateTime.now();
        final n = await fila.recuperarAbandonadas(limiteSemSinal);
        if (n > 0) print('[worker] $n tarefa(s) abandonada(s) de volta à fila');
      }
      if (emAndamento >= simultaneas) {
        await Future<void>.delayed(intervalo);
        continue;
      }
      final tarefa = await fila.reservar(id);
      if (tarefa == null) {
        await Future<void>.delayed(intervalo);
        continue;
      }
      emAndamento++;
      unawaited(_executar(tarefa).whenComplete(() => emAndamento--));
    }
  }

  static Future<void> _ping(Tarefa t) async {
    print('[worker] ping recebido: ${t.dados}');
  }
}

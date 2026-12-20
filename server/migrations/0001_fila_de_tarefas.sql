-- Fila de tarefas agendadas executadas pelo worker.
CREATE TABLE tarefa (
  id BIGSERIAL PRIMARY KEY,
  tipo TEXT NOT NULL,
  dados JSONB NOT NULL DEFAULT '{}'::jsonb,
  estado TEXT NOT NULL DEFAULT 'pendente'
    CHECK (estado IN ('pendente', 'executando', 'concluida', 'falhou')),
  executar_em TIMESTAMPTZ NOT NULL DEFAULT now(),
  tentativas INT NOT NULL DEFAULT 0,
  reservada_por TEXT,
  reservada_em TIMESTAMPTZ,
  concluida_em TIMESTAMPTZ,
  erro TEXT,
  criada_em TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX tarefa_pendente_idx ON tarefa (executar_em, id)
  WHERE estado = 'pendente';

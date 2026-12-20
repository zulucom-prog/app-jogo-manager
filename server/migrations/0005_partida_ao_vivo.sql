-- Etapa 5: partida ao vivo e intervenções do gestor durante o jogo.

ALTER TABLE partida DROP CONSTRAINT partida_estado_check;
ALTER TABLE partida ADD CONSTRAINT partida_estado_check
  CHECK (estado IN ('agendada', 'ao_vivo', 'encerrada'));

-- Tempo real que a partida leva para ir do minuto 0 ao 90.
ALTER TABLE partida ADD COLUMN duracao_segundos INT NOT NULL DEFAULT 300;
-- Último minuto de jogo já simulado e a situação dos dois times nele.
ALTER TABLE partida ADD COLUMN minuto_atual INT NOT NULL DEFAULT 0;
ALTER TABLE partida ADD COLUMN situacao JSONB;
ALTER TABLE partida ADD COLUMN iniciada_em TIMESTAMPTZ;

-- Pedidos do gestor durante o jogo. O worker aplica no minuto seguinte e
-- registra em que minuto aplicou: com a semente, isso permite refazer a
-- partida exatamente igual.
CREATE TABLE intervencao_partida (
  id BIGSERIAL PRIMARY KEY,
  partida_id BIGINT NOT NULL REFERENCES partida(id) ON DELETE CASCADE,
  clube_id BIGINT NOT NULL REFERENCES clube(id),
  usuario_id BIGINT REFERENCES usuario(id),
  lado TEXT NOT NULL CHECK (lado IN ('mandante', 'visitante')),
  dados JSONB NOT NULL,
  estado TEXT NOT NULL DEFAULT 'pendente'
    CHECK (estado IN ('pendente', 'aplicada', 'recusada')),
  minuto_aplicada INT,
  motivo TEXT,
  criada_em TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX intervencao_pendente_idx ON intervencao_partida (partida_id, id)
  WHERE estado = 'pendente';

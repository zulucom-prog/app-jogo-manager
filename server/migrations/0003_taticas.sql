-- Etapa 3: táticas salvas. Cada salvamento é uma nova linha; a mais recente
-- é a "última tática válida", usada quando o gestor está ausente.
CREATE TABLE tatica (
  id BIGSERIAL PRIMARY KEY,
  clube_id BIGINT NOT NULL REFERENCES clube(id) ON DELETE CASCADE,
  dados JSONB NOT NULL,
  autor TEXT NOT NULL CHECK (autor IN ('humano', 'ia')),
  usuario_id BIGINT REFERENCES usuario(id),
  salva_em TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX tatica_clube_idx ON tatica (clube_id, id DESC);

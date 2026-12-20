-- Etapa 4: temporadas, competições, partidas, eventos e classificação.

CREATE TABLE temporada (
  id BIGSERIAL PRIMARY KEY,
  universo_id BIGINT NOT NULL REFERENCES universo(id) ON DELETE CASCADE,
  numero INT NOT NULL,
  estado TEXT NOT NULL DEFAULT 'em_andamento'
    CHECK (estado IN ('em_andamento', 'encerrada')),
  iniciada_em TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (universo_id, numero)
);

CREATE TABLE competicao (
  id BIGSERIAL PRIMARY KEY,
  temporada_id BIGINT NOT NULL REFERENCES temporada(id) ON DELETE CASCADE,
  nome TEXT NOT NULL,
  tipo TEXT NOT NULL CHECK (tipo IN ('pontos_corridos')),
  rodadas INT NOT NULL
);

CREATE TABLE partida (
  id BIGSERIAL PRIMARY KEY,
  competicao_id BIGINT NOT NULL REFERENCES competicao(id) ON DELETE CASCADE,
  rodada INT NOT NULL,
  mandante_id BIGINT NOT NULL REFERENCES clube(id),
  visitante_id BIGINT NOT NULL REFERENCES clube(id),
  agendada_para TIMESTAMPTZ NOT NULL,
  estado TEXT NOT NULL DEFAULT 'agendada'
    CHECK (estado IN ('agendada', 'encerrada')),
  semente BIGINT NOT NULL,
  gols_mandante INT,
  gols_visitante INT,
  -- Táticas usadas, versão do motor e estatísticas, para auditoria e replay.
  dados JSONB,
  encerrada_em TIMESTAMPTZ
);
CREATE INDEX partida_competicao_idx ON partida (competicao_id, rodada);

CREATE TABLE evento_partida (
  partida_id BIGINT NOT NULL REFERENCES partida(id) ON DELETE CASCADE,
  sequencia INT NOT NULL,
  minuto INT NOT NULL,
  tipo TEXT NOT NULL,
  dados JSONB NOT NULL,
  PRIMARY KEY (partida_id, sequencia)
);

CREATE TABLE classificacao (
  competicao_id BIGINT NOT NULL REFERENCES competicao(id) ON DELETE CASCADE,
  clube_id BIGINT NOT NULL REFERENCES clube(id),
  pontos INT NOT NULL DEFAULT 0,
  jogos INT NOT NULL DEFAULT 0,
  vitorias INT NOT NULL DEFAULT 0,
  empates INT NOT NULL DEFAULT 0,
  derrotas INT NOT NULL DEFAULT 0,
  gols_pro INT NOT NULL DEFAULT 0,
  gols_contra INT NOT NULL DEFAULT 0,
  PRIMARY KEY (competicao_id, clube_id)
);

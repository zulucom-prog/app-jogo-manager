-- Etapa 2: contas, sessões, ligas (universos), clubes, atletas e participações.

CREATE TABLE usuario (
  id BIGSERIAL PRIMARY KEY,
  email TEXT NOT NULL UNIQUE,
  nome TEXT NOT NULL,
  senha_hash TEXT NOT NULL,
  criado_em TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE sessao (
  token_hash TEXT PRIMARY KEY,
  usuario_id BIGINT NOT NULL REFERENCES usuario(id) ON DELETE CASCADE,
  criada_em TIMESTAMPTZ NOT NULL DEFAULT now(),
  expira_em TIMESTAMPTZ NOT NULL
);

CREATE TABLE universo (
  id BIGSERIAL PRIMARY KEY,
  nome TEXT NOT NULL,
  organizador_id BIGINT NOT NULL REFERENCES usuario(id),
  codigo_convite TEXT NOT NULL UNIQUE,
  configuracao JSONB NOT NULL,
  semente BIGINT NOT NULL,
  estado TEXT NOT NULL DEFAULT 'aguardando'
    CHECK (estado IN ('aguardando', 'em_andamento', 'encerrada')),
  criado_em TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE clube (
  id BIGSERIAL PRIMARY KEY,
  universo_id BIGINT NOT NULL REFERENCES universo(id) ON DELETE CASCADE,
  nome TEXT NOT NULL,
  nivel NUMERIC(5, 2) NOT NULL,
  controlador TEXT NOT NULL DEFAULT 'ia' CHECK (controlador IN ('ia', 'humano')),
  saldo BIGINT NOT NULL,
  UNIQUE (universo_id, nome)
);

CREATE TABLE atleta (
  id BIGSERIAL PRIMARY KEY,
  universo_id BIGINT NOT NULL REFERENCES universo(id) ON DELETE CASCADE,
  clube_id BIGINT REFERENCES clube(id),
  nome TEXT NOT NULL,
  idade INT NOT NULL,
  posicao TEXT NOT NULL,
  secundarias TEXT[] NOT NULL DEFAULT '{}',
  atributos JSONB NOT NULL
);
CREATE INDEX atleta_clube_idx ON atleta (clube_id);

CREATE TABLE participacao (
  universo_id BIGINT NOT NULL REFERENCES universo(id) ON DELETE CASCADE,
  usuario_id BIGINT NOT NULL REFERENCES usuario(id),
  clube_id BIGINT NOT NULL REFERENCES clube(id),
  estado TEXT NOT NULL DEFAULT 'ativo'
    CHECK (estado IN ('ativo', 'ausente', 'inativo', 'abandonou')),
  entrou_em TIMESTAMPTZ NOT NULL DEFAULT now(),
  ultima_atividade TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (universo_id, usuario_id)
);
-- Um clube só pode ter um gestor humano ativo por vez.
CREATE UNIQUE INDEX participacao_clube_ativo_idx ON participacao (clube_id)
  WHERE estado <> 'abandonou';

CREATE TABLE auditoria (
  id BIGSERIAL PRIMARY KEY,
  universo_id BIGINT REFERENCES universo(id) ON DELETE CASCADE,
  usuario_id BIGINT REFERENCES usuario(id),
  acao TEXT NOT NULL,
  dados JSONB NOT NULL DEFAULT '{}'::jsonb,
  criada_em TIMESTAMPTZ NOT NULL DEFAULT now()
);

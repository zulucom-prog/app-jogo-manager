-- Etapa 7: o gestor pode deixar o clube (abandono). O clube volta para a IA
-- e fica livre para outra pessoa, mesmo com a liga em andamento.
--
-- A mesma pessoa pode sair e voltar à liga (com outro clube ou o mesmo), por
-- isso a participação ganha um id próprio e o histórico fica guardado.
ALTER TABLE participacao DROP CONSTRAINT participacao_pkey;
ALTER TABLE participacao ADD COLUMN id BIGSERIAL PRIMARY KEY;
ALTER TABLE participacao ADD COLUMN saiu_em TIMESTAMPTZ;

-- Cada pessoa tem no máximo uma participação em vigor por liga.
CREATE UNIQUE INDEX participacao_usuario_ativo_idx
  ON participacao (universo_id, usuario_id) WHERE estado <> 'abandonou';

-- Etapa 6: virada de temporada, gestor ausente e IA durante o jogo.

-- Resultado final da temporada (campeão e tabela) e quando terminou.
ALTER TABLE temporada ADD COLUMN dados JSONB;
ALTER TABLE temporada ADD COLUMN encerrada_em TIMESTAMPTZ;

-- Como a competição foi agendada, para a próxima temporada seguir igual.
ALTER TABLE competicao ADD COLUMN intervalo_minutos INT;
ALTER TABLE competicao ADD COLUMN duracao_segundos INT NOT NULL DEFAULT 300;

-- Gestor ausente: quando a IA assumiu e o aviso a mostrar quando ele voltar.
ALTER TABLE participacao ADD COLUMN ia_assumiu_em TIMESTAMPTZ;
ALTER TABLE participacao ADD COLUMN aviso TEXT;

-- Intervenções feitas pela IA ficam gravadas como as do gestor (replay).
ALTER TABLE intervencao_partida ADD COLUMN autor TEXT NOT NULL DEFAULT 'gestor'
  CHECK (autor IN ('gestor', 'ia'));

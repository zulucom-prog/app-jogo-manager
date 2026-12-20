# Estado do projeto

Atualizado a cada etapa entregue. Etapas descritas no [documento de análise](https://claude.ai/artifact/X2aqs2HuWLVEj47Nw3DmZW).

## Etapa 0 — Fundação (concluída)

### Implementado
- Workspace Dart com pacote `engine` e `server`.
- Gerador aleatório reprodutível (`Aleatorio`), idêntico no servidor e no app web.
- API em Dart (shelf) com `GET /saude`, que verifica o banco.
- Migrações SQL automáticas ao subir a API ou o worker.
- Fila de tarefas no PostgreSQL com `FOR UPDATE SKIP LOCKED` e worker que executa tarefas vencidas.
- Docker Compose com PostgreSQL 16, API e worker.
- App Flutter com tela que mostra se o servidor e o banco estão funcionando.
- Integração contínua no GitHub Actions rodando todos os testes.

### Testado automaticamente
- Motor (6 testes): reprodutibilidade, distribuição, sementes derivadas por minuto, sequência de referência.
- Servidor (9 testes): migrações do zero e idempotentes; fila respeita horário; 50 tarefas com 5 workers simultâneos rodam uma vez cada; falhas registradas; `/saude` e 404.
- App (2 testes): tela de sucesso e tela de servidor fora do ar.

### Verificado manualmente
- `docker compose up` sobe tudo; `/saude` responde `{"status":"ok","banco":"ok"}`; tarefa `ping` inserida no banco foi executada pelo worker.
- `flutter build web` compila.

### Pendente
- Ainda não testado em Windows real nem em celular Android físico.
- Nenhuma funcionalidade de jogo ainda (começa na etapa 1).

## Etapa 1 — Motor isolado (concluída)

### Implementado
- Modelos: posições, atributos, atletas, clubes, formações (4-4-2, 4-3-3, 3-5-2, 4-5-1), estilos e pressão.
- Gerador de clubes e atletas fictícios, reprodutível pela semente (nomes inventados e substituíveis).
- Escalação automática dos melhores 11 por formação (usada pela IA e como sugestão).
- Motor minuto a minuto conforme as fórmulas do documento: posse, chance, gol, faltas, cartões, expulsão, cansaço, moral, entrosamento, mando de campo.
- Intervenções durante a partida: substituição (até 5) e mudança de formação, estilo e pressão, valendo a partir do minuto seguinte.
- Eventos com placar e zona do campo, convertíveis em JSON para o servidor transmitir.
- Comandos de terminal `bin/simular.dart` (narra uma partida) e `bin/calibrar.dart` (estatísticas de milhares de jogos, com saída CSV opcional).

### Testado automaticamente (35 testes no motor)
- Mesma semente gera a mesma partida; sementes diferentes geram partidas diferentes.
- Intervenção no minuto 60 não muda nada até o minuto 60 e muda o que vem depois.
- Estilo ofensivo gera mais finalizações que o defensivo; pressão alta cansa mais.
- Regras de substituição (limite, quem saiu não volta, atleta inválido recusado).
- Segundo amarelo vira vermelho e deixa o time com 10.
- Time de nível 75 vence mais que o triplo de vezes que o de nível 60, mas zebras acontecem.
- Médias de gols e empates ficam em faixas de sanidade.
- Liga simulada fica perto das médias do Brasileirão 2019-2024.

### Calibração (comparada ao Brasileirão Série A 2019-2024)
Gols, vitórias do mandante, empates, visitante, cartões e pontos do campeão,
4º e 17º ficaram aderentes às médias reais. Detalhes, fontes e diferenças
restantes em [docs/CALIBRACAO.md](docs/CALIBRACAO.md).

### Pendente
- Revisar a faixa de níveis quando o universo de clubes for definido (o lanterna simulado faz cerca de 29 pontos; o real, 23).
- IA fazendo substituições e mudanças táticas durante o jogo (fica para depois da etapa 5).
- O app não roda o motor; desde a etapa 4 só o servidor simula as partidas.
- `math.exp` pode diferir no último dígito entre plataformas; por isso só o servidor calcula partidas.

## Etapa 2 — Contas e ligas (concluída)

### Implementado
- Banco: usuários, sessões, ligas (universos), clubes, atletas, participações e auditoria.
- API: cadastro (`POST /contas`), login (`POST /sessoes`), `GET /eu`, criar liga (`POST /ligas`), minhas ligas (`GET /ligas`), detalhes (`GET /ligas/{id}`), prévia do convite (`GET /convites/{codigo}`), assumir clube (`POST /convites/{codigo}/entrar`), elenco (`GET /clubes/{id}/elenco`).
- Senhas com PBKDF2-SHA256 e sal; só o hash do token de sessão fica no banco; sessões valem 30 dias.
- Liga gera de 4 a 20 clubes fictícios com 22 atletas cada (motor da etapa 1), código de convite de 6 caracteres e link.
- Configuração da liga: quantidade de clubes, completar com IA ou não, saldo inicial, dias e horário das partidas.
- App: login e cadastro (sessão lembrada no aparelho), Minhas ligas, Criar liga, Entrar por convite (código ou link), detalhes da liga com copiar código/link, elenco de cada clube.

### Testado automaticamente
- Servidor (23 testes no total): cadastro, e-mail repetido, validações, login, rotas protegidas, senha em hash, criação de liga com 22 atletas por clube, dois participantes na mesma liga, clube já escolhido, 5 pedidos simultâneos pelo mesmo clube (só um vence), privacidade entre ligas, auditoria.
- App (8 testes): cadastro leva a Minhas ligas, senha curta não é enviada, sessão restaurada, entrar por convite escolhendo clube, erro de código inexistente, link de convite abre o convite após login.

### Verificado manualmente
- Fluxo completo pela API real: duas contas, uma liga, cada uma com seu clube.

### Pendente
- ~~"Completar com IA = não" só registrado~~: resolvido na etapa 4.
- Recuperação de senha e login com Google/Apple ficam para antes da publicação.
- Links de convite abrem o app web; no celular serão tratados na etapa de publicação.

## Etapa 3 — Elenco e tática (concluída)

### Implementado
- Tabela `tatica`: cada salvamento é uma nova linha; a mais recente é a "última tática válida" (usada na ausência do gestor, etapa 4).
- API: `GET /clubes/{id}/tatica` (vigente ou sugestão automática), `PUT /clubes/{id}/tatica` (valida formação, 11 atletas distintos do elenco, estilo e pressão), `POST /clubes/{id}/tatica/sugestao`.
- Só o gestor do clube vê e muda a tática do próprio clube.
- IA: ao criar a liga, todos os clubes recebem uma tática automática; clubes da IA variam a formação.
- App: tela "Meu clube" com abas Tática e Elenco. Editor com formação, estilo, pressão, campo visto de cima, troca de atletas tocando na vaga (trocar dois titulares inverte as posições), escalação automática, força por setor e aviso de atleta fora de posição (círculo laranja).

### Testado automaticamente
- Servidor (29 testes no total): IA salva tática para todos os clubes; tática vigente com 11 do elenco; salvar vira a última válida; 6 tipos de tática inválida recusados sem apagar a anterior; tática de outro clube bloqueada; sugestão quando não há tática.
- App (12 testes no total): 11 vagas no campo; trocar titular por reserva e salvar; trocar dois titulares; estilo, formação e escalação automática enviados ao salvar.

### Pendente
- Treinos, condicionamento e desenvolvimento dos atletas ficam para etapas posteriores.
- Atletas lesionados ou suspensos ainda não existem; a escalação automática já aceita uma lista de indisponíveis.

## Etapa 4 — Calendário e partidas no horário (concluída)

### Implementado
- Banco: temporada, competição, partida, lances (`evento_partida`) e classificação.
- Calendário de pontos corridos em turno e returno (método do círculo), nos dias e horário da liga, horário de Brasília (UTC−3).
- `POST /ligas/{id}/iniciar`: só o organizador, uma única vez; com "completar com IA = não" os clubes sem gestor saem antes do sorteio; `intervaloMinutos` (1 a 1440) opcional para testes.
- Worker: cada partida vira uma tarefa agendada; no horário o servidor simula com o motor, grava os lances, as estatísticas, a versão do motor e a tática usada, e atualiza a classificação na mesma transação. Repetir a tarefa não conta o jogo duas vezes.
- Gestor ausente: o clube joga com a última tática salva; se ela ficou inválida, a IA monta uma substituta (fica registrado qual foi usada).
- API: `GET /ligas/{id}/classificacao`, `GET /ligas/{id}/partidas`, `GET /partidas/{id}` (lances só depois de encerrada).
- App: botão **Iniciar liga** com modo de teste, tela Campeonato (classificação e jogos por rodada) e tela da partida (placar, estatísticas, gols, cartões e substituições).
- Migrações com trava no banco: API e worker podem subir ao mesmo tempo sem conflito.

### Testado automaticamente
- Servidor (47 testes no total): só o organizador inicia e só uma vez; ninguém entra depois do início; calendário com todos os confrontos de ida e volta; partidas só rodam no horário; ausente joga com a última tática; classificação bate com os resultados e é igual para os dois usuários; refazer a partida com a mesma semente dá o mesmo placar; tarefa repetida não duplica; liga só com humanos; detalhe com lances e nomes; migrações simultâneas.
- App (16 testes no total): iniciar em modo de teste (e recusar intervalo inválido), iniciar sem modo de teste, classificação, jogos por rodada com horário de Brasília e detalhe da partida.

### Verificado manualmente
- API e worker reais, liga de 4 clubes com 2 usuários e rodada a cada 1 minuto: as rodadas foram disputadas no horário e a classificação ficou idêntica para os dois.

### Pendente
- Ver a partida ao vivo (2D) e intervir durante o jogo: etapa 5.
- IA fazendo substituições durante o jogo; lesões e suspensões.
- Virada de temporada e inatividade de gestor: etapa 6.

## Próxima: Etapa 5 — Partida ao vivo
Transmissão dos lances por WebSocket, campo 2D, substituições e mudança tática durante o jogo valendo a partir do minuto seguinte.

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
- ~~IA fazendo substituições e mudanças táticas durante o jogo~~: feito na etapa 6.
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
- ~~Ver a partida ao vivo e intervir durante o jogo~~: feito na etapa 5.
- IA fazendo substituições durante o jogo; lesões e suspensões.
- ~~Virada de temporada e inatividade de gestor~~: feito na etapa 6.

## Etapa 5 — Partida ao vivo (concluída)

### Implementado
- A partida acontece em tempo real: o worker simula um minuto de jogo a cada `duração / 90` segundos e grava, minuto a minuto, lances, placar parcial e a situação dos dois times.
- Duração configurável por liga (`duracaoPartidaMinutos`, 1 a 60; padrão 5). No modo de teste a partida dura no máximo 80% do intervalo entre rodadas.
- Intervenções do gestor durante o jogo (`POST /partidas/{id}/intervencoes`): substituição (até 5) e mudança de formação, estilo e pressão. Valem a partir do minuto seguinte; pedidos impossíveis são recusados com o motivo. Só o gestor de um dos clubes pode intervir, e só com a partida em andamento.
- Transmissão: WebSocket `GET /partidas/{id}/ao-vivo/ws?token=...` e consulta `GET /partidas/{id}/ao-vivo?desde=N` (mesmo formato). O app usa o WebSocket e, se ele falhar, consulta a cada segundo.
- Reprodutibilidade: cada intervenção aplicada fica gravada com o minuto. Semente + táticas + intervenções refazem a partida exatamente igual.
- Retomada: se o worker cair no meio de uma partida, a tarefa volta para a fila depois de 2 minutos sem sinal de vida e a partida continua do minuto em que parou, sem repetir nem perder lances.
- Worker roda várias partidas ao mesmo tempo (todas as da rodada).
- App: tela Ao vivo com campo 2D (jogadores por formação, bola indo para a zona do lance ou para o ataque de quem tem a posse, movimento animado), placar, relógio e lances; painel **Mexer no time** com substituição (mostra posição e condição física) e tática; avisos de pedido aplicado ou recusado. Duração da partida escolhida ao criar a liga.

### Testado automaticamente
- Motor (37 testes): intervenções em JSON (válidas e inválidas) e situação ao vivo (campo, reservas, substituições).
- Servidor (55 testes no total): duração padrão e modo de teste; intervenção no minuto 30 aplicada no minuto certo e refeita igual pela semente; pedido impossível recusado com motivo; 403 para quem não é gestor do jogo; 400 para pedido torto; 409 antes e depois do jogo; queda do worker no minuto 39 e retomada com o mesmo resultado; WebSocket do início ao apito final, com cada lance uma vez e em ordem; WebSocket não repete mensagens antes do início; fila devolve tarefas abandonadas; worker roda tarefas longas em paralelo.
- App (21 testes no total): placar, relógio, campo com 22 jogadores e bola, lance novo chegando; substituição enviada e aviso quando aplicada; mudança tática manda só o que mudou; aviso de recusa; quem só assiste não vê o painel; fim de jogo.

### Verificado manualmente
- API e worker reais com dois usuários assistindo pelo WebSocket: substituição no minuto 20 e mudança tática no minuto 60 aplicadas nesses minutos; classificação igual para os dois.
- App no navegador: lista de jogos com AO VIVO, tela ao vivo com o campo 2D e o painel de substituição.

### Pendente
- ~~A IA ainda não faz substituições nem muda a tática durante o jogo~~: feito na etapa 6.
- Lesões e suspensões.
- O campo 2D mostra a bola por zona e posse (não há trajetória lance a lance). Uma animação mais rica fica para depois.
- A API lê o banco a cada meio segundo para cada pessoa assistindo; para muitas pessoas, trocar por aviso do banco (LISTEN/NOTIFY).
- ~~Virada de temporada e inatividade de gestor~~: feito na etapa 6.

## Etapa 6 — Temporadas e gestor ausente (concluída)

### Implementado
- Universo persistente: quando a última partida termina, o worker encerra a temporada (campeão e tabela final guardados), envelhece e evolui os atletas, atualiza o nível dos clubes e a escalação da IA e cria a próxima temporada com os mesmos clubes, no mesmo ritmo (dias da liga ou modo de teste). Tudo numa transação; repetir a virada não duplica.
- Evolução dos atletas pela idade (até 21: +1 a +3 por atributo, sem passar do potencial; 22–24: 0 a +2; 25–29: −1 a +1; 30–32: −2 a 0; 33+: −3 a −1), reproduzível pela semente da liga.
- Gestor ausente (regra do Telmo): sem entrar no app durante 25% das rodadas da temporada, seguidas (arredondado para cima), a IA assume o clube. Qualquer acesso ao app conta como atividade. Ao voltar, o gestor retoma o clube e vê um aviso com as partidas e os resultados da IA. A vaga não fica livre para outros.
- IA durante o jogo, para clubes sem gestor ou com gestor ausente: a partir dos 60' troca o atleta de linha mais cansado (até 3 trocas); aos 70' perdendo vai para o ataque; aos 80' ganhando recua. As decisões ficam gravadas como intervenções (autor IA), então o replay continua exato.
- Cada partida guarda o retrato dos dois elencos no apito inicial; retomada e replay usam esse retrato mesmo depois de os atletas evoluírem.
- API: `GET /ligas/{id}/temporadas`, `?temporada=N` em classificação e jogos, `DELETE /ligas/{id}/aviso`; detalhes da liga com temporada atual, situação do gestor e aviso.
- App: aba Temporadas (campeões e tabela final de cada temporada), "Temporada N" na liga, aviso de quando a IA comandou o clube, gestor ausente marcado na lista de clubes.
- Assistir a uma partida pelo WebSocket também conta como uso do app.

### Verificado manualmente
- API e worker reais, liga de 4 clubes com rodada a cada minuto: um gestor usando o app e outro sumido. A IA assumiu só o clube do sumido, na rodada 3; ao voltar ele viu o aviso com os resultados. Ao fim da 6ª rodada a temporada 1 fechou com o campeão registrado, a temporada 2 foi criada com 12 jogos e os 88 atletas ficaram um ano mais velhos. Esse teste revelou uma falha (os dois últimos jogos terminando juntos impediam a virada), já corrigida e coberta por teste.

### Testado automaticamente
- Motor (43 testes): decisões da IA (trocas só depois dos 60', no máximo 3, sem trocar goleiro; mudanças de estilo aos 70' e 80'; mesmas decisões para a mesma partida), evolução por idade, clube em JSON.
- Servidor (60 testes no total): virada completa (campeão = 1º da tabela, temporada 2 zerada com 12 jogos no futuro, atletas com a evolução esperada pela semente, virada repetida não duplica); gestor sumido passa a ausente na rodada 3 de 6, clube não fica livre, aviso ao voltar com 4 partidas, aviso dispensado; IA mexe só nos clubes que comanda e todas as partidas se refazem iguais; os dois jogos da última rodada terminando juntos ainda viram a temporada uma vez só.
- App (23 testes no total): aviso da IA e botão Entendi, gestor ausente na lista, histórico de temporadas com campeão e tabela final.

### Pendente
- No modo de teste, com rodadas a cada minuto, 25% da temporada passa em poucos minutos: quem não estiver com o app aberto vira ausente rápido. É o comportamento esperado da regra.
- Saída e entrada de atletas (aposentadoria, base, transferências) e finanças entre temporadas, que dependem do módulo de Fair Play Financeiro (regras oficiais ainda por validar).
- Pausa configurável entre temporadas (hoje a próxima começa no próximo dia de jogo).
- ~~O gestor ainda não pode sair da liga por conta própria~~: feito na etapa 7.

## Etapa 7 — Validação em dois celulares (preparada; falta o teste nos aparelhos do Telmo)

### Implementado
- Celulares na mesma rede Wi-Fi abrem o jogo no navegador em `http://IP-DO-COMPUTADOR:8080`: a API entrega o app compilado (`flutter build web`) na mesma porta. Nada a instalar no celular, funciona em Android e iPhone.
- No navegador, o app fala com o servidor do mesmo endereço da página, e o link de convite aponta para esse endereço (serve para mandar aos amigos da rede).
- App instalado (APK Android): campo **Servidor** na tela de login para digitar o IP do computador; só grava se o servidor responder. O GitHub Actions gera o APK a cada mudança no app (workflow "APK Android"). Permissão de internet e HTTP sem criptografia liberados só para a prova de conceito.
- Troca de gestor (critério 8, "abandono" do requisito 5.1): o gestor pode **Deixar o clube**. A IA assume na hora, com elenco, saldo, tática e campanha como estão, e o clube fica livre no convite mesmo com a liga em andamento. Quem entra recebe o clube nas mesmas condições. Os clubes da IA desde o início continuam fechados depois do início. Quem saiu pode voltar por convite a um clube livre; o histórico de participações fica guardado (migração 0007).
- Guia do teste: [docs/VALIDACAO_DOIS_CELULARES.md](docs/VALIDACAO_DOIS_CELULARES.md), com rede, firewall do Windows, APK e o roteiro dos 8 critérios de aceite.

### Testado automaticamente
- Servidor (68 testes no total): gestor sai no meio da temporada, a IA joga a rodada seguinte, outra pessoa assume pelo convite e recebe o mesmo elenco, saldo, tática e pontos, e a partir daí o clube joga com ela; só clubes deixados ficam livres depois do início; quem saiu pode voltar; organizador que sai continua organizando; app servido na mesma porta sem atrapalhar as respostas da API.
- App (29 testes no total): endereço do servidor (página, IP digitado, link de convite), troca do servidor só com servidor respondendo, convite para clube deixado e botão Deixar o clube.

### Verificado manualmente (ensaio com dois celulares simulados)
- API e worker reais, app aberto pelo IP da máquina (não localhost) em dois aparelhos simulados (Android e iPhone) e um terceiro para a troca de gestor, liga de 4 clubes em modo de teste (rodada a cada 2 minutos).
- Os dois aparelhos assistiram ao mesmo jogo ao mesmo tempo: mesmo minuto, mesmo placar, mesmos lances; classificação idêntica para todos.
- O amigo deixou o clube pelo app após a rodada 1; na rodada 2 a IA comandou o clube; uma terceira pessoa abriu o link de convite, assumiu o clube com os 2 jogos e 1 ponto da campanha, e a partir da rodada 3 o clube jogou com ela.

### Pendente
- O teste nos celulares de verdade, pelo roteiro do guia (depende do Telmo).
- O organizador ainda não pode tirar um gestor da liga; só o próprio gestor sai.
- Acesso fora da rede de casa (internet) e HTTPS: exigem hospedar o servidor, fica para depois da prova de conceito.
- APK assinado com chave de desenvolvimento; publicação nas lojas é etapa posterior.

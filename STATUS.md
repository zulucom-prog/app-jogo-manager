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

### Testado automaticamente (34 testes no motor)
- Mesma semente gera a mesma partida; sementes diferentes geram partidas diferentes.
- Intervenção no minuto 60 não muda nada até o minuto 60 e muda o que vem depois.
- Estilo ofensivo gera mais finalizações que o defensivo; pressão alta cansa mais.
- Regras de substituição (limite, quem saiu não volta, atleta inválido recusado).
- Segundo amarelo vira vermelho e deixa o time com 10.
- Time de nível 75 vence mais que o triplo de vezes que o de nível 60, mas zebras acontecem.
- Médias de gols e empates ficam em faixas de sanidade.

### Calibração atual (parâmetros PROVISÓRIOS, 10.000 jogos)
```
Jogos simulados:            10000
Média de gols por jogo:     2.35
Vitórias do mandante:       41.3%
Empates:                    24.4%
Vitórias do visitante:      34.3%
Finalizações por jogo:      19.1
Amarelos por jogo:          2.45
Vermelhos por jogo:         0.126
Mais forte vence (dif >= 8): 68.6% de 5460 jogos
Tempo: 6552 ms (0.66 ms por jogo)
```
Esses números ainda não foram comparados com estatísticas reais. As faixas-alvo
precisam ser coletadas e validadas antes de fixar os pesos.

### Pendente
- Calibração contra dados reais de campeonatos.
- IA fazendo substituições e mudanças táticas durante o jogo (etapa 4).
- O app ainda não usa o motor; o servidor passa a usá-lo na etapa 4.
- `math.exp` pode diferir no último dígito entre plataformas; por isso só o servidor calcula partidas.

## Próxima: Etapa 2 — Contas e ligas
Cadastro, login, criar liga, convite por código e link, escolher clube, completar com IA.

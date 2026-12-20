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

## Próxima: Etapa 1 — Motor isolado
Geração de atletas e clubes fictícios e simulação minuto a minuto pelo terminal.

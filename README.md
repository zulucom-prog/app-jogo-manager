# App de gestão de futebol (nome provisório)

Aplicativo mobile original de gestão de futebol, multiplayer em ligas privadas,
com universo persistente e partidas simuladas no servidor.

- **Plano e arquitetura:** [documento de análise](https://claude.ai/artifact/X2aqs2HuWLVEj47Nw3DmZW)
- **O que já funciona e o que falta:** [STATUS.md](STATUS.md)
- **Como instalar e rodar no Windows (passo a passo):** [docs/INSTALACAO_WINDOWS.md](docs/INSTALACAO_WINDOWS.md)
- **Como testar em dois celulares (etapa 7):** [docs/VALIDACAO_DOIS_CELULARES.md](docs/VALIDACAO_DOIS_CELULARES.md)

## Estrutura

| Pasta | O que tem | Linguagem |
| --- | --- | --- |
| `packages/engine` | Motor de simulação e modelos compartilhados entre app e servidor | Dart |
| `server` | API (`bin/api.dart`), worker de tarefas agendadas (`bin/worker.dart`), migrações do banco (`migrations/`) | Dart |
| `app` | Aplicativo Flutter (Android, iOS, web) | Dart + Flutter |
| `docker-compose.yml` | Sobe banco PostgreSQL, API e worker com um comando | — |

## Comandos rápidos

```bash
docker compose up --build        # sobe banco, API e worker
# abra http://localhost:8080/saude

dart pub get                     # na raiz: baixa dependências do motor e do servidor
cd packages/engine && dart test  # testes do motor
cd server && dart test -j 1      # testes do servidor (precisa do banco ligado)
cd app && flutter test           # testes do app
cd app && flutter run -d chrome --web-port 5000  # abre o app no navegador

cd packages/engine
dart run bin/simular.dart 42 72 64 ofensivo:60  # narra uma partida (semente, níveis, mudança tática)
dart run bin/calibrar.dart 20                   # 20 temporadas simuladas, comparáveis ao Brasileirão
```

## Princípios

- **O servidor decide tudo.** O app só mostra e envia decisões; resultados nunca são calculados no celular.
- **Tudo é reproduzível.** Cada partida terá uma semente salva; o gerador aleatório dá o mesmo resultado no servidor e no app.
- **Nada se apaga.** Finanças e transferências serão registros imutáveis, para auditoria e para o universo persistente.
- **Regras são dados.** Pesos do motor, limites do mercado e regras do Fair Play Financeiro ficarão em tabelas versionadas.

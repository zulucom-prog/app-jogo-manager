# Instalação e execução no Windows (passo a passo)

Este guia parte do zero: não precisa saber programar para seguir. Reserve
cerca de 1 hora na primeira vez, por causa dos downloads. Os passos 1 a 3 são
feitos uma vez só.

> Sempre que o guia disser "abra o PowerShell", clique no menu Iniciar,
> digite **PowerShell** e abra o aplicativo **Windows PowerShell**.

## 1. Instalar o Git

O Git baixa o código do GitHub para o seu computador.

1. Acesse https://git-scm.com/download/win e baixe o instalador.
2. Execute e clique em **Next** em todas as telas (as opções padrão servem).
3. Para conferir, abra o PowerShell e digite:
   ```powershell
   git --version
   ```
   Deve aparecer algo como `git version 2.x`.

## 2. Instalar o Docker Desktop

O Docker roda o banco de dados e o servidor sem você precisar instalá-los um a um.

1. Abra o PowerShell **como administrador** (clique com o botão direito em
   Windows PowerShell e escolha **Executar como administrador**) e digite:
   ```powershell
   wsl --install
   ```
   Reinicie o computador quando terminar. (O WSL é um componente do Windows
   que o Docker usa. Se aparecer que já está instalado, siga em frente.)
2. Acesse https://www.docker.com/products/docker-desktop/ e baixe o
   **Docker Desktop for Windows**.
3. Instale com as opções padrão (deixe marcado **Use WSL 2**).
4. Abra o **Docker Desktop** pelo menu Iniciar e espere aparecer
   **Engine running** no canto inferior esquerdo. Pode pular o login.
5. Para conferir, no PowerShell:
   ```powershell
   docker --version
   docker compose version
   ```

> O Docker Desktop precisa estar aberto sempre que você for rodar o servidor.

## 3. Instalar o Flutter

O Flutter compila o aplicativo. Ele já traz o Dart, a linguagem do servidor.

1. Instale o **Visual Studio Code**: https://code.visualstudio.com/
2. Abra o VS Code, clique no ícone de quadradinhos (Extensões) à esquerda,
   procure **Flutter** e instale a extensão oficial (da Dart Code).
3. Aperte `Ctrl+Shift+P`, digite **Flutter: New Project** e confirme.
   O VS Code vai oferecer **Download SDK**: aceite, escolha uma pasta como
   `C:\dev` e, ao final, clique em **Add SDK to PATH**.
   (Pode cancelar a criação do projeto depois que o SDK for instalado.)
4. Feche e abra o PowerShell de novo e confira:
   ```powershell
   flutter --version
   dart --version
   ```
5. Instale também o **Google Chrome**, se ainda não tiver: é onde o app
   vai rodar durante o desenvolvimento.

O comando `flutter doctor` mostra o que falta. Para esta fase, basta ter
**Flutter** e **Chrome** com ✓. Itens de Android Studio e Visual Studio só
serão necessários para gerar o app de celular, mais adiante.

## 4. Baixar o projeto

No PowerShell:

```powershell
cd $HOME
git clone https://github.com/zulucom-prog/app-jogo-manager.git
cd app-jogo-manager
```

O Git pode abrir uma janela pedindo login no GitHub: entre com sua conta.

## 5. Ligar o servidor

Com o Docker Desktop aberto, na pasta do projeto:

```powershell
docker compose up --build
```

Na primeira vez demora alguns minutos. Está pronto quando aparecer
`API ouvindo em http://localhost:8080`. Deixe essa janela aberta.

Abra o navegador em http://localhost:8080/saude. Deve aparecer:

```json
{"status":"ok","banco":"ok","versaoMotor":"0.1.0"}
```

Para desligar: aperte `Ctrl+C` nessa janela. Os dados ficam guardados para a
próxima vez. Para apagar o banco e começar do zero: `docker compose down -v`.

## 6. Abrir o aplicativo

Abra **outra** janela do PowerShell:

```powershell
cd $HOME\app-jogo-manager\app
flutter pub get
flutter run -d chrome --web-port 5000
```

O Chrome abre na tela de login. Clique em **Não tem conta? Cadastre-se**,
crie sua conta e depois **Criar liga**. Na tela da liga aparece o código de
convite e o botão **Copiar link**.

### Testar com dois participantes no mesmo computador

1. Na primeira janela, crie a liga e escolha seu clube.
2. Abra uma janela anônima do Chrome (`Ctrl+Shift+N`) e cole o link de
   convite (algo como `http://localhost:5000/#/convite/ABC234`).
3. Cadastre outra conta (outro e-mail). A tela do convite abre sozinha:
   escolha um clube livre.
4. Volte à primeira janela e puxe a lista da liga para baixo para atualizar:
   o clube do amigo aparece com o nome dele.

### Montar a tática

Na tela da liga, toque em **Meu clube: tática e elenco**. Na aba **Tática**:
escolha a formação, o estilo e a pressão; toque num jogador no campo para
trocá-lo; use **Automática** para a melhor escalação da formação; e toque em
**Salvar tática**. Um círculo laranja indica atleta fora da posição.

### Iniciar a liga e ver os jogos

1. Só quem criou a liga vê o botão **Iniciar liga**. Depois de iniciar,
   ninguém mais entra e a tabela de jogos (turno e returno) é gerada.
2. Para testar sem esperar os dias de jogo, ligue **Modo de teste** e informe
   os minutos entre rodadas (para assistir com calma, use 3 ou mais). No modo
   de teste cada partida dura no máximo 80% do intervalo. Sem o modo de
   teste, os jogos seguem os dias e o horário da liga (horário de Brasília) e
   duram o tempo escolhido ao criar a liga (padrão: 5 minutos).
3. Os jogos são disputados sozinhos pelo servidor (o "worker" do passo 5),
   mesmo com o app fechado. Quem não mexeu na tática joga com a última
   tática salva.
4. Toque em **Campeonato: classificação e jogos**, aba **Jogos**. Partidas
   com **AO VIVO** podem ser assistidas: o campo mostra os jogadores e a
   bola, com placar, minuto e lances. Se a partida for do seu clube, o botão
   **Mexer no time** permite substituir (até 5) e mudar formação, estilo e
   pressão; a mudança vale a partir do minuto seguinte e o app avisa quando
   ela foi feita (ou por que foi recusada). Abrir uma partida agendada deixa
   a tela esperando o início.
5. Depois do apito final, toque na partida para ver o resumo.
6. Quando a última partida termina, a temporada fecha sozinha: o campeão fica
   registrado na aba **Temporadas**, os atletas ficam um ano mais velhos
   (jovens melhoram, veteranos caem) e a temporada seguinte começa com os
   mesmos clubes, no mesmo ritmo. A liga não acaba.

### Gestor ausente

Se você ficar sem abrir o app durante 25% das rodadas da temporada, seguidas
(por exemplo, 5 das 18 rodadas de uma liga de 10 clubes), a IA passa a
comandar o seu clube: ela faz substituições e muda a tática durante os jogos.
O clube continua sendo seu. Quando você voltar, o comando volta para você e a
tela da liga mostra quantas partidas a IA comandou e os resultados.

### Deixar o clube

No fim da tela da liga, **Deixar o clube** entrega o clube para a IA e o deixa
livre no convite, mesmo com a liga em andamento. Quem assumir recebe o clube
como está: atletas, saldo, tática e pontos.

### Jogar nos celulares

Para abrir o jogo em celulares da mesma rede Wi-Fi e conferir os critérios de
aceite, siga [VALIDACAO_DOIS_CELULARES.md](VALIDACAO_DOIS_CELULARES.md).

## 7. Rodar os testes automáticos

Com o servidor ligado (passo 5), em outra janela do PowerShell:

```powershell
cd $HOME\app-jogo-manager
dart pub get

cd packages\engine
dart test

cd ..\..\server
dart test -j 1

cd ..\app
flutter test
```

Cada comando deve terminar com **All tests passed!**.

## Problemas comuns

| Sintoma | Causa provável | Solução |
| --- | --- | --- |
| `docker: command not found` ou erro de conexão com o Docker | Docker Desktop fechado | Abra o Docker Desktop e espere **Engine running** |
| `port is already allocated` na porta 5432 | Já existe um PostgreSQL instalado no Windows | Pare o serviço **postgresql** em Serviços do Windows, ou troque `"5432:5432"` por `"5433:5432"` no `docker-compose.yml` (e use `$env:DB_PORT="5433"` antes de `dart test`) |
| `flutter` não é reconhecido | Flutter fora do PATH | Feche e abra o PowerShell; se persistir, repita o passo 3.3 |
| App mostra "Não foi possível falar com o servidor" | Servidor desligado | Faça o passo 5 e tente de novo |
| Testes do servidor falham com erro de conexão | Banco desligado | Ligue o servidor (passo 5) antes de `dart test` |

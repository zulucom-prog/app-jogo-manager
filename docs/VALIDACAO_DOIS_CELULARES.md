# Etapa 7: testar o jogo em dois celulares

Este guia mostra como jogar uma liga em dois celulares de verdade, usando o
seu computador como servidor, e como conferir os 8 critérios de aceite da
prova de conceito. Leva uns 45 minutos.

## O que você vai precisar

- O computador com Windows já preparado pelo guia
  [INSTALACAO_WINDOWS.md](INSTALACAO_WINDOWS.md) (passos 1 a 4: Git, Docker
  Desktop, Flutter e o projeto baixado).
- Dois celulares (Android ou iPhone) **na mesma rede Wi-Fi do computador**.
  Redes de visitante costumam bloquear a conversa entre aparelhos: use a rede
  principal da casa.
- Duas pessoas, ou você com um celular em cada mão.
- Para o critério 8 (troca de gestor), um terceiro e-mail (pode ser inventado,
  como `amigo2@teste.com`: o app não manda e-mail).

## 1. Atualizar o projeto e preparar o app

Abra o PowerShell e digite:

```powershell
cd $HOME\app-jogo-manager
git pull
cd app
flutter pub get
flutter build web
cd ..
```

O `flutter build web` gera o app para navegador na pasta `app\build\web`. O
servidor entrega essa pasta aos celulares, então **repita esse comando sempre
que baixar uma versão nova** (`git pull`).

## 2. Ligar o servidor

Com o Docker Desktop aberto (espere **Engine running**):

```powershell
docker compose up --build
```

Está pronto quando aparecer:

```
API ouvindo em http://localhost:8080
App para navegador em http://localhost:8080 (nos celulares, troque localhost pelo IP do computador)
```

Deixe essa janela aberta. No computador, abra http://localhost:8080 no Chrome:
deve aparecer a tela de login do jogo.

> Se a segunda linha não aparecer, o servidor não achou o app: volte ao passo 1
> e confira se o `flutter build web` terminou com **✓ Built build\web**.

## 3. Descobrir o endereço do computador na rede

Em **outra** janela do PowerShell:

```powershell
ipconfig
```

Procure o bloco **Adaptador de Rede sem Fio Wi-Fi** (ou **Ethernet**, se o
computador estiver no cabo) e a linha **Endereço IPv4**, algo como
`192.168.0.10`. Esse é o **IP do computador**. Anote.

> O IP pode mudar quando o computador reinicia. Se um dia o celular parar de
> achar o servidor, rode `ipconfig` de novo.

## 4. Liberar o acesso no Firewall do Windows (uma vez só)

Abra o PowerShell **como administrador** (botão direito em Windows PowerShell >
**Executar como administrador**) e digite:

```powershell
New-NetFirewallRule -DisplayName "Gestor de Futebol" -Direction Inbound -Protocol TCP -LocalPort 8080 -Action Allow -Profile Private
```

Depois confira se a sua rede Wi-Fi está como **Privada**: Configurações >
Rede e Internet > Wi-Fi > clique no nome da rede > **Tipo de perfil de rede:
Privada**.

> Para desfazer depois: `Remove-NetFirewallRule -DisplayName "Gestor de Futebol"`.

## 5. Abrir o jogo nos celulares

Nos dois celulares, abra o navegador (Chrome no Android, Safari no iPhone) e
digite, trocando pelo IP que você anotou:

```
http://192.168.0.10:8080
```

Primeiro teste rápido: `http://192.168.0.10:8080/saude` deve mostrar
`{"status":"ok","banco":"ok",...}`. Se não abrir, veja **Problemas comuns** no
fim do guia.

Dica: no menu do navegador, **Adicionar à tela inicial** cria um ícone do jogo
como se fosse um app.

### Opcional: instalar o app no Android (APK)

O navegador basta para o teste. Se quiser ver o app instalado num Android:

1. No GitHub, abra o repositório > aba **Actions** > **APK Android** > a
   execução mais recente com ✓ verde > no fim da página, em **Artifacts**,
   baixe **gestor-de-futebol-apk** (vem um `.zip`).
2. Descompacte e mande o arquivo `app-release.apk` para o celular (cabo USB,
   Google Drive ou WhatsApp para você mesmo).
3. No celular, toque no arquivo. O Android vai pedir para **permitir instalar
   apps desta fonte**: permita e instale. Pode aparecer um aviso do Play
   Protect por ser um app fora da loja: toque em **Instalar mesmo assim**.
4. Abra o **Gestor de Futebol**. Na tela de login, toque em **Servidor:**
   embaixo, digite o IP do computador (só `192.168.0.10`) e toque em **Testar
   e salvar**. O app só aceita se o servidor responder.

No iPhone, por enquanto, só pelo navegador (instalar fora da App Store exige
conta de desenvolvedor da Apple).

## 6. Roteiro dos critérios de aceite

Chame os celulares de **A** (quem organiza) e **B** (o amigo). Marque cada
item conforme for conferindo.

### Preparar a liga (critério 1)

1. **A**: toque em **Não tem conta? Cadastre-se**, crie a conta e toque em
   **Criar liga**. Use 4 clubes, deixe **Completar vagas com clubes da IA**
   ligado e a duração de cada partida em 5 minutos. Escolha um clube.
2. **A**: na tela da liga, toque em **Copiar link** e mande o link para B
   (WhatsApp, por exemplo).
3. **B**: abra o link, crie a conta e escolha outro clube.
4. **A**: puxe a tela da liga para baixo: o clube de B aparece com o nome dele.

| # | Critério | O que conferir | OK? |
|---|---|---|---|
| 1 | Dois participantes na mesma competição em aparelhos diferentes | A e B aparecem como gestores na lista de clubes da mesma liga | ☐ |

### Iniciar e jogar as primeiras rodadas (critérios 2, 3, 5 e 6)

5. **A**: toque em **Iniciar liga**, ligue **Modo de teste** e use **3**
   minutos entre rodadas. Cada jogo dura cerca de 2 minutos e meio.
6. **A e B**: toque em **Campeonato: classificação e jogos** > aba **Jogos**.
   Veja o horário de cada rodada (horário de Brasília).
7. Quando a rodada 1 começar, o jogo de vocês aparece com **AO VIVO**. Os dois
   tocam nele para assistir.
8. **B**: durante o jogo, toque em **Mexer no time** e faça uma substituição,
   ou mude o estilo para **Ofensivo** com pressão alta.
9. Depois do apito final, olhem a aba **Classificação** nos dois celulares.

| # | Critério | O que conferir | OK? |
|---|---|---|---|
| 2 | As partidas acontecem nos horários programados | A rodada 1 começou no horário mostrado na aba Jogos, sem ninguém apertar nada, e as seguintes a cada 3 minutos | ☐ |
| 3 | As intervenções alteram os acontecimentos posteriores | B viu o aviso de que a mudança foi feita no minuto seguinte ao pedido, e a mudança aparece no "Seu time" (formação, estilo, substituições). Que a mudança altera os lances seguintes é provado pelos testes automáticos do motor (`packages/engine/test/partida_test.dart`, teste "não alteram nada antes do minuto e alteram o que vem depois"): com o mesmo sorteio, o jogo é igual até o minuto do pedido e muda depois dele | ☐ |
| 5 | Os resultados são consistentes para todos | No mesmo instante, os dois celulares mostram o mesmo minuto, o mesmo placar e os mesmos lances; no fim, a mesma classificação | ☐ |
| 6 | A classificação é atualizada corretamente | Depois de cada rodada: vitória vale 3 pontos, empate 1; jogos, gols e saldo batem com os resultados da aba Jogos | ☐ |

![Os dois celulares assistindo ao mesmo jogo: mesmo minuto, mesmo placar](imagens/dois-celulares-ao-vivo.png)

### Ausência de um participante (critério 4)

10. **B**: feche o navegador (ou o app) e fique **duas rodadas inteiras** sem
    abrir. Com 6 rodadas por temporada, 25% são 2 rodadas: a partir da
    terceira rodada sem entrar, a IA comanda o clube de B.
11. **A**: continue acompanhando. Os jogos de B acontecem normalmente; na lista
    de clubes, o de B aparece como **ausente, IA no comando**.
12. **B**: abra o jogo de novo. Na tela da liga aparece o aviso de quantas
    partidas a IA comandou e os resultados. Toque em **Entendi**.

| # | Critério | O que conferir | OK? |
|---|---|---|---|
| 4 | A ausência de um participante não interrompe a competição | As rodadas seguiram com B fora; B recebeu o aviso ao voltar e retomou o clube | ☐ |

### Troca de gestor (critério 8)

13. **B**: na tela da liga, role até o fim, toque em **Deixar o clube** e
    confirme. A liga some da lista de B.
14. **A**: a liga mostra **Há 1 clube sem gestor** com o código do convite, e
    o clube de B aparece como administrado pela IA. As rodadas continuam.
15. **B**: toque no ícone de sair (canto superior direito), crie uma conta
    nova com o terceiro e-mail, toque em **Entrar por convite**, digite o
    código e assuma o clube que ficou livre.
16. Confira, com a conta nova, **Meu clube: tática e elenco** e a
    classificação.

| # | Critério | O que conferir | OK? |
|---|---|---|---|
| 8 | A substituição de um gestor preserva a continuidade do clube | O novo gestor recebeu o mesmo clube: mesmos atletas, mesma tática, mesmos pontos e jogos na tabela. Só os clubes deixados por alguém aparecem livres; os da IA desde o início, não | ☐ |

![Clube sem gestor visto pelo organizador](imagens/clube-sem-gestor.png)
![Outra pessoa assumindo o clube deixado](imagens/assumir-clube-deixado.png)

### Fim da temporada (critério 7)

17. Espere a 6ª rodada terminar (cerca de 18 minutos depois da primeira).
18. Na aba **Temporadas**: a temporada 1 aparece encerrada, com o campeão e a
    tabela final. A liga mostra **Temporada 2**, e a aba Jogos traz o
    calendário novo.
19. Abra o elenco de um clube: os atletas estão um ano mais velhos.

| # | Critério | O que conferir | OK? |
|---|---|---|---|
| 7 | A transição de temporada preserva o histórico e o estado dos clubes | Campeão e tabela da temporada 1 guardados; temporada 2 com os mesmos clubes, os mesmos gestores (inclusive o novo do passo 15), os mesmos atletas mais velhos | ☐ |

Quando terminar, me mande quais itens ficaram OK e o que estranhou (de
preferência com print da tela).

Para desligar: `Ctrl+C` na janela do `docker compose`. Para começar do zero
num próximo teste: `docker compose down -v`.

## Problemas comuns

| Sintoma | Causa provável | Solução |
| --- | --- | --- |
| O celular não abre `http://IP:8080` (demora e dá erro) | Firewall bloqueando, ou rede marcada como Pública | Refaça o passo 4 e confira o perfil **Privada** |
| Abre no computador, mas em nenhum celular | Celular em outra rede (dados móveis, rede de visitante) ou roteador com "isolamento de clientes" | Ligue o Wi-Fi do celular na mesma rede do computador; se o roteador tiver "AP isolation", desligue |
| Funcionava e parou depois de reiniciar o computador | O IP mudou | Rode `ipconfig` de novo e use o novo IP |
| `http://IP:8080/saude` abre, mas `http://IP:8080` mostra **Not Found** | App para navegador não foi gerado | Passo 1 (`flutter build web`) e depois `docker compose up` de novo |
| O celular mostra a versão antiga depois de um `git pull` | O navegador guardou a versão anterior | Refaça o `flutter build web` e recarregue a página no celular (feche e abra a aba) |
| APK: **App não instalado** | Já existe uma versão anterior instalada com outra assinatura | Desinstale o Gestor de Futebol do celular e instale de novo |
| APK: **Não foi possível falar com o servidor** ao testar | IP errado ou servidor desligado | Confira o IP (passo 3) e se a janela do `docker compose` está aberta |

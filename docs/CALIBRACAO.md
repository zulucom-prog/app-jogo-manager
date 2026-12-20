# Calibração do motor de partidas

O motor é calibrado para reproduzir as médias reais do Campeonato Brasileiro
Série A. Jogos de gestão comerciais não publicam estatísticas das suas
simulações, então a referência prática é o próprio campeonato real.

## Referência: Brasileirão Série A, 2019 a 2024

Calculado a partir do conjunto público de dados
[adaoduque/Brasileirao_Dataset](https://github.com/adaoduque/Brasileirao_Dataset)
(arquivos `campeonato-brasileiro-full.csv` e
`campeonato-brasileiro-estatisticas-full.csv`, consultados em 20/12/2026).
Partidas agrupadas pelo ano da data do jogo (a temporada 2020 terminou em
fevereiro de 2021). Finalizações e cartões existem só até 2023 no conjunto.

| Ano | Jogos | Gols/jogo | Mandante | Empate | Visitante | Finalizações/jogo | Amarelos/jogo | Vermelhos/jogo |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 2019 | 380 | 2,31 | 48,4% | 25,8% | 25,8% | 27,2 | 4,30 | 0,27 |
| 2020 | 268 | 2,44 | 43,7% | 29,1% | 27,2% | 25,2 | 4,44 | 0,30 |
| 2021 | 492 | 2,30 | 46,3% | 29,1% | 24,6% | 25,4 | 4,32 | 0,22 |
| 2022 | 380 | 2,38 | 44,2% | 28,4% | 27,4% | 27,2 | 4,80 | 0,29 |
| 2023 | 380 | 2,49 | 46,8% | 25,8% | 27,4% | 27,0 | 5,18 | 0,28 |
| 2024 | 380 | 2,44 | 47,4% | 26,6% | 26,1% | — | — | — |
| **Total** | **2.280** | **2,39** | **46,3%** | **27,5%** | **26,3%** | **26,4** | **4,60** | **0,27** |

Pontuação por temporada (últimas 6 temporadas completas do conjunto, 2019 a 2024):

| Temporada | Campeão | 4º | 17º | Último |
| --- | --- | --- | --- | --- |
| 2019 | 90 | 65 | 36 | 20 |
| 2020 | 71 | 66 | 41 | 27 |
| 2021 | 84 | 58 | 43 | 15 |
| 2022 | 81 | 65 | 37 | 22 |
| 2023 | 70 | 66 | 43 | 24 |
| 2024 | 79 | 68 | 42 | 30 |
| **Média** | **79** | **65** | **40** | **23** |

## Resultado do motor (versão 0.2.0)

`dart run bin/calibrar.dart 20`: 20 temporadas de 20 clubes fictícios com
níveis sorteados entre 56 e 76, turno e returno (7.600 jogos).

| Indicador | Brasileirão 2019-2024 | Motor | Situação |
| --- | --- | --- | --- |
| Gols por jogo | 2,39 | 2,38 | Aderente |
| Vitórias do mandante | 46,3% | 47,3% | Aderente |
| Empates | 27,5% | 26,0% | Aderente (1,5 ponto abaixo) |
| Vitórias do visitante | 26,3% | 26,7% | Aderente |
| Finalizações por jogo | 26,4 | 24,6 | Próximo (o motor só conta finalizações de chances criadas) |
| Amarelos por jogo | 4,60 | 4,52 | Aderente |
| Vermelhos por jogo | 0,27 | 0,25 | Aderente |
| Pontos do campeão | 79 | 77,6 | Aderente |
| Pontos do 4º | 65 | 66,0 | Aderente |
| Pontos do 17º | 40 | 39,0 | Aderente |
| Pontos do último | 23 | 29,4 | Acima: a liga simulada tem lanterna menos fraca que a real |

## Limitações

- O equilíbrio da tabela depende da faixa de níveis dos clubes (56 a 76).
  Quando o universo de clubes for definido, a faixa deve ser revista.
- A diferença do lanterna pode ser corrigida com uma distribuição de níveis
  com cauda inferior mais longa (alguns clubes bem mais fracos).
- O teste `liga simulada fica perto das médias do Brasileirão` protege essas
  médias contra mudanças acidentais no motor.

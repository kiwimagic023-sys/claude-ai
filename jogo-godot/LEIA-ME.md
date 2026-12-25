# Lume

Jogo de um toque para Godot 4.2 ou mais novo. Um vaga-lume gira em volta das flores; toque na hora certa para voar até a próxima.

## Abrir no Godot
No gerenciador de projetos, toque em **Importar** e escolha o `.zip` (ou o `project.godot`). Depois, aperte ▶.

## Regras
- A flor perde pétalas enquanto você gira nela. Se todas caírem, fim de jogo.
- Pólen vale 1 ponto. Cardos vermelhos derrubam você. As laterais rebatem.
- Sair antes de completar uma volta mantém a sequência, que multiplica os pontos (até x5).

## Onde mexer
- **Dificuldade:** abra `cenas/principal.tscn`, selecione o nó `Principal` e mude os valores no Inspetor.
- **Cores das flores:** lista `CORES` em `scripts/flor.gd`.
- **Cores do céu:** lista `CEUS` em `scripts/fundo.gd`.
- **Sons:** troque os arquivos em `sons/` mantendo os nomes.

A fonte Lilita One usa a licença SIL OFL (`fontes/OFL.txt`). Desenhos e sons foram feitos para este jogo.

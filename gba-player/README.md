# GBA de bolso

App para jogar no celular um cartucho de GBA que você tenha, com controles por toque.
Projeto independente, sem relação com o site deste repositório. **Não contém nenhum jogo.**

## Análise da ROM usada nos testes
| Item | Valor |
|---|---|
| Jogo | Pokémon FireRed (USA, Europe) Rev 1, código `BPRE` |
| Tamanho | 16 MB (SHA-1 `dd5945db9b930750cb39d00c84da8571feebf417`) |
| Plataforma | Game Boy Advance, CPU ARM7TDMI, tela 240×160 |
| Save | Flash 1 Mbit (128 KB) |
| Estrutura | RPG: exploração em grade e batalhas por turnos; código, mapas, gráficos e áudio no mesmo binário |

A ROM é código de máquina do GBA; não há como convertê-la fielmente em código nativo.
Por isso o app embute o núcleo [mGBA](https://mgba.io) 0.10.5 (licença MPL 2.0) compilado para
WebAssembly, que executa o jogo original sem alterações.

## Controles
Direcional, **A** (confirmar/interagir), **B** (cancelar; segure para correr depois de ganhar os tênis),
**L**, **R**, **START** (menu do jogo), **SELECT**. O botão **☰** abre o menu do app
(volume, tamanho e opacidade dos botões, estados rápidos, exportar/importar `.sav`).
**1×/2×/4×** é o avanço rápido.

## Instalar no Android
1. Passe o `.apk` para o celular e toque nele.
2. Permita "instalar apps desconhecidos" para o app que abriu o arquivo.
3. Abra **GBA de bolso**. Para salvar, use **SAVE** no menu START do jogo.

Antes de desinstalar ou trocar por um APK assinado com outra chave, exporte o `.sav` pelo menu ☰.

## iPhone
Hospede o conteúdo de `dist/web/` em qualquer site HTTPS, abra no Safari, escolha a sua ROM e use
Compartilhar → Adicionar à Tela de Início. Depois da primeira abertura funciona offline.

## Gerar os pacotes
Requer Node 22, Playwright (só para o ícone e os testes), Emscripten, CMake e, para o APK,
`apt install aapt apksigner zipalign dalvik-exchange android-sdk-platform-23` e um JDK.

```sh
node scripts/make-icons.mjs
./scripts/build-core.sh
node scripts/build-web.mjs                        # dist/web (sem ROM)
./scripts/build-apk.sh                            # dist/gba-de-bolso.apk (pede a ROM ao abrir)
ROM=/caminho/jogo.gba ./scripts/build-apk.sh      # dist/jogo-pessoal.apk
ROM=/caminho/jogo.gba node scripts/build-web.mjs  # dist/pessoal/jogo.html (arquivo único)
```
Pacotes com ROM são para uso pessoal: não publique nem compartilhe. ROMs, saves e pacotes estão no `.gitignore`.

## Testes
`tests/smoke.mjs`, `tests/web.mjs` e `tests/apk-assets.mjs` (Chromium emulando celular; veja o topo de cada um).

## Limitações
- Sem cabo link e sem adaptador sem fio: trocas e batalhas com outra pessoa não funcionam,
  inclusive evoluções que dependem de troca.
- Testado em Chromium emulando celular, não em aparelho físico nem no Safari.

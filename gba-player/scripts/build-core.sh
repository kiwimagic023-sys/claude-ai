#!/usr/bin/env bash
# Compila o núcleo mGBA para WebAssembly. Requer o Emscripten ativo (emcc no PATH) e cmake.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION=0.10.5
B="$ROOT/build"
mkdir -p "$B/src" "$B/core"
[ -d "$B/src/mgba-$VERSION" ] || curl -sSL "https://codeload.github.com/mgba-emu/mgba/tar.gz/refs/tags/$VERSION" | tar xz -C "$B/src"
SRC="$B/src/mgba-$VERSION"
emcmake cmake -S "$SRC" -B "$B/mgba" -DCMAKE_BUILD_TYPE=Release \
  -DLIBMGBA_ONLY=ON -DBUILD_STATIC=ON -DBUILD_SHARED=OFF -DDISABLE_DEPS=ON \
  -DM_CORE_GB=OFF -DM_CORE_GBA=ON -DDISABLE_THREADING=ON -DCMAKE_C_FLAGS="-D_GNU_SOURCE -flto"
cmake --build "$B/mgba" -j"$(nproc)"
# os mesmos -D usados pela biblioteca, para o layout das structs coincidir
DEFS=$(grep -rh '^C_DEFINES' "$B/mgba/CMakeFiles/mgba.dir/flags.make" | cut -d= -f2-)
eval "emcc -O3 -flto $DEFS -I'$SRC/include' -I'$B/mgba/include' '$ROOT/native/glue.c' '$B/mgba/libmgba.a' \
  -sMODULARIZE=1 -sEXPORT_NAME=createCore -sENVIRONMENT=web -sSINGLE_FILE=1 \
  -sINITIAL_MEMORY=100663296 -sFILESYSTEM=0 \
  -sEXPORTED_FUNCTIONS=_malloc,_free -sEXPORTED_RUNTIME_METHODS=HEAPU8,HEAP16 \
  -o '$B/core/core.js'"
ls -l "$B/core/core.js"

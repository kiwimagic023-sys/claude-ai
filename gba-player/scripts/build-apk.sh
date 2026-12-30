#!/usr/bin/env bash
# Gera o APK. Uso: [ROM=/caminho/jogo.gba] scripts/build-apk.sh
# Com ROM, o APK é de uso pessoal (não distribua). Sem ROM, o app pede o arquivo na primeira abertura.
# Ubuntu: apt install aapt apksigner zipalign dalvik-exchange android-sdk-platform-23
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ANDROID_JAR="${ANDROID_JAR:-/usr/lib/android-sdk/platforms/android-23/android.jar}"
B="$ROOT/build/apk"
node "$ROOT/scripts/build-web.mjs" >/dev/null
rm -rf "$B"; mkdir -p "$B/assets" "$B/classes" "$B/res/drawable-xxxhdpi" "$ROOT/dist"
cp "$ROOT"/dist/web/{index.html,app.js,core.js,style.css} "$B/assets/"
cp -r "$ROOT/android/res/values" "$B/res/"
cp "$ROOT/build/icons/icon-192.png" "$B/res/drawable-xxxhdpi/icon.png"
CFG="window.NO_SW=true;"
NAME=gba-de-bolso
if [ -n "${ROM:-}" ]; then
  cp "$ROM" "$B/assets/rom.gba"; CFG="${CFG}window.BUNDLED_ROM='rom.gba';"; NAME=jogo-pessoal
fi
echo "$CFG" > "$B/assets/config.js"
sed -i 's|<script src="core.js"></script>|<script src="config.js"></script>\n&|; /manifest.webmanifest\|apple-touch-icon/d' "$B/assets/index.html"

aapt2 compile --dir "$B/res" -o "$B/res.zip"
aapt2 link -o "$B/unaligned.apk" -I "$ANDROID_JAR" --manifest "$ROOT/android/AndroidManifest.xml" \
  --min-sdk-version 24 --target-sdk-version 34 --version-code 1 --version-name 1.0 -A "$B/assets" "$B/res.zip"
javac -nowarn -Xlint:-options -source 8 -target 8 -bootclasspath "$ANDROID_JAR" -d "$B/classes" $(find "$ROOT/android/java" -name '*.java')
dalvik-exchange --dex --min-sdk-version=24 --output="$B/classes.dex" "$B/classes"
(cd "$B" && zip -q unaligned.apk classes.dex)
zipalign -f -p 4 "$B/unaligned.apk" "$B/aligned.apk"
KS="$ROOT/build/assinatura.keystore"   # guarde este arquivo para poder atualizar o app sem desinstalar
[ -f "$KS" ] || keytool -genkeypair -keystore "$KS" -storepass android -keypass android -alias app \
  -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=GBA de bolso" >/dev/null 2>&1
apksigner sign --ks "$KS" --ks-pass pass:android --key-pass pass:android --out "$ROOT/dist/$NAME.apk" "$B/aligned.apk"
rm -f "$ROOT/dist/$NAME.apk.idsig"
apksigner verify "$ROOT/dist/$NAME.apk"
ls -l "$ROOT/dist/$NAME.apk"

#!/bin/sh
# Runs every check of the macOS port and writes window renders to build/ui.
# usage: check.sh <big archive> <folder inside it> <linux 7zz from 7-Zip ZS>
# The 7zz is the reference build used to create the sample archives (Docker).
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
big=$1
folder=$2
oracle=$3
bin="$root/build/mac/bin"
products="$root/mac/app/.build/release"
sample="$root/build/sample"
ui="$root/build/ui"
log="$root/build/check.log"

"$root/mac/build-app.sh" >/dev/null
if [ ! -e "$sample/chain.7z" ]; then
  "$root/mac/test/make-samples.sh" "$oracle" "$sample"
  docker run --rm -v "$oracle":/7zz:ro -v "$sample":/s debian:stable-slim sh -euc '
    mkdir -p /s/enc && cd /s/in
    /7zz a -bso0 -psecret -mhe=on -m0=zstd /s/enc/header-encrypted.7z .
    /7zz a -bso0 -psecret -m0=zstd /s/enc/data-encrypted.7z .'
fi

{
  echo "== command line: sample round trip"
  "$root/mac/test/sample-roundtrip.sh" "$bin/nanazip" "$sample"

  echo "== archives the engine creates, extracted by the reference build"
  "$root/mac/test/create-roundtrip.sh" "$bin/engine-probe" "$bin" "$oracle" "$sample/in" "$root/build/created"

  echo "== NanaZipKit"
  for archive in "$big" "$sample/chain.7z" "$sample/enc/header-encrypted.7z"; do
    "$products/nanazip-kit-check" "$archive" "$root/build/kit-scratch" secret
  done

  echo "== window behaviour and renders"
  rm -rf "$ui" "$root/build/ui-out"
  "$products/nanazip-ui-check" "$big" "$sample/enc/data-encrypted.7z" secret "$ui" "$folder" "$root/build/ui-out/big" -AppleLanguages "(en)"
  "$products/nanazip-ui-check" "$sample/chain.7z" "$sample/enc/data-encrypted.7z" secret "$ui/sample" sub "$root/build/ui-out/sample" -AppleLanguages "(en)"
  "$products/nanazip-ui-check" "$sample/chain.7z" "$sample/enc/data-encrypted.7z" secret "$ui/zh-Hans" sub "$root/build/ui-out/zh" -AppleLanguages "(zh-Hans)"
  rm -rf "$root/build/ui-out/zh"

  echo "== files extracted through the window model match the archive headers"
  echo "== the archive made through the New Archive model, extracted by the reference build"
  docker run --rm -v "$oracle":/7zz:ro -v "$root/build/ui-out/sample":/w:ro debian:stable-slim sh -uc '
    /7zz x -bso0 -bsp0 -p"correct horse" -o/tmp/out /w/created.7z && diff -r /w/chain /tmp/out \
      && echo "ok    created.7z (encrypted names, Zstandard) extracts identically with the reference 7-Zip ZS" \
      || { echo "FAIL  created.7z"; exit 1; }'
  rm -f "$root"/build/ui-out/*/created.7z
  python3 "$root/mac/test/verify-extract.py" "$bin/nanazip" "$big" "$root/build/ui-out/big/$(basename "$big" .7z)"
  python3 "$root/mac/test/verify-extract.py" "$bin/nanazip" "$sample/chain.7z" "$root/build/ui-out/sample/chain"
  rm -rf "$root/build/ui-out"

  echo "== the app itself"
  "$root/mac/test/file-associations.sh" "$root/build/mac/NanaZip.app" "$bin/launch-services"
  codesign --verify --deep --strict "$root/build/mac/NanaZip.app"
  "$root/build/mac/NanaZip.app/Contents/Helpers/nanazip" t -bso0 -bsp0 "$sample/chain.7z" && echo "ok    the bundled command line tests an archive"
  python3 "$root/mac/app/Resources/check-localization.py" "$root/build/loc" "$root/mac/engine/NanaZipEngine.cpp" \
    "$root/mac/app/Resources/zh-Hans.lproj/Localizable.strings"
  for language in en zh-Hans; do
    NANAZIP_UI_CHECK_DIR="$ui/app-$language" NANAZIP_UI_CHECK_OPEN="$big" \
      "$root/build/mac/NanaZip.app/Contents/MacOS/NanaZip" -AppleLanguages "($language)"
    NANAZIP_UI_CHECK_DIR="$ui/app-welcome-$language" \
      "$root/build/mac/NanaZip.app/Contents/MacOS/NanaZip" -AppleLanguages "($language)"
  done
  grep -q "Extract All" "$ui/app-en/menu.txt" && grep -q "全部解压缩" "$ui/app-zh-Hans/menu.txt" \
    && echo "ok    the app's menus follow the language: English and Simplified Chinese"
} > "$log" 2>&1 || { cat "$log"; echo "CHECK FAILED"; exit 1; }

if grep -E "^FAIL|WARNING|reentrant" "$log"; then
  echo "CHECK FAILED"
  exit 1
fi
grep -c "^ok" "$log" | sed 's/$/ checks passed/'

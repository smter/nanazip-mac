#!/bin/sh
# Builds build/mac/NanaZip.app from the engine (make -C mac) and the Swift
# package in mac/app.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
out="$root/build/mac"
app="$out/NanaZip.app"

"$root/mac/prepare-src.sh" >/dev/null
make -C "$root/mac" -j"$(sysctl -n hw.ncpu)" >/dev/null

# SwiftPM does not notice when the static library it links has changed.
products="$root/mac/app/.build/release"
if [ "$out/lib/libNanaZipEngine.a" -nt "$products/NanaZip" ]; then
  rm -f "$products/NanaZip" "$products/nanazip-kit-check" "$products/nanazip-ui-check"
fi
swift build -c release --package-path "$root/mac/app" 2>&1 | grep -E "error|warning|Compiling|Build" || true
cp "$out/bin/NanaZip.Core.so" "$products/"

version=$(sed -n 's/.*MILE_PROJECT_DOT_VERSION_STRING "\(.*\)"/\1/p' "$out/gen/Mile.Project.Version.h")
short=$(echo "$version" | cut -d. -f1-2)

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks" "$app/Contents/Resources"
cp "$products/NanaZip" "$app/Contents/MacOS/NanaZip"
cp "$out/bin/NanaZip.Core.so" "$app/Contents/Frameworks/"
sed -e "s/@VERSION@/$version/" -e "s/@SHORT_VERSION@/$short/" \
  "$root/mac/app/Resources/Info.plist" > "$app/Contents/Info.plist"
for extra in "$root"/mac/app/Resources/*; do
  case "$extra" in */Info.plist) ;; *) cp -R "$extra" "$app/Contents/Resources/" ;; esac
done

codesign --force --sign - "$app/Contents/Frameworks/NanaZip.Core.so"
codesign --force --sign - "$app"
echo "$app"

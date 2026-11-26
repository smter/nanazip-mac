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
# The compiler lists every localized string it sees; check-localization.py
# compares that list with the translations.
mkdir -p "$root/build/loc"
swift build -c release --package-path "$root/mac/app" \
  -Xswiftc -emit-localized-strings -Xswiftc -emit-localized-strings-path -Xswiftc "$root/build/loc" 2>&1 | grep -E "error|warning|Compiling|Build" || true
# The check tools run unbundled from $products and look beside themselves for
# the codec module and the translations.
cp "$out/bin/NanaZip.Core.so" "$products/"
rm -rf "$products"/*.lproj
cp -R "$root"/mac/app/Resources/*.lproj "$products/"

swiftc -O "$root/mac/test/launch-services.swift" -o "$out/bin/launch-services"

version=$(sed -n 's/.*MILE_PROJECT_DOT_VERSION_STRING "\(.*\)"/\1/p' "$out/gen/Mile.Project.Version.h")
resources="$root/mac/app/Resources"
assets="$root/NanaZip/Assets/OriginalAssets/NanaZip"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks" "$app/Contents/Helpers" "$app/Contents/Resources"
cp "$products/NanaZip" "$app/Contents/MacOS/NanaZip"
cp "$out/bin/NanaZip.Core.so" "$app/Contents/Frameworks/"
# The command line loads the codec module from its own directory. It cannot
# sit beside the app executable: "nanazip" and "NanaZip" are one name on a
# case-insensitive volume.
cp "$out/bin/nanazip" "$app/Contents/Helpers/nanazip"
ln -s ../Frameworks/NanaZip.Core.so "$app/Contents/Helpers/NanaZip.Core.so"

python3 "$resources/make-info-plist.py" "$version" "$app/Contents/Info.plist"
"$resources/make-icns.sh" "$assets/Standard/Standard_1024.png" 824 "$app/Contents/Resources/NanaZip.icns"
"$resources/make-icns.sh" "$assets/ArchiveFile/ArchiveFile_1024.png" 1024 "$app/Contents/Resources/ArchiveFile.icns"
cp "$resources/Credits.html" "$app/Contents/Resources/"
if ls "$resources"/*.lproj >/dev/null 2>&1; then cp -R "$resources"/*.lproj "$app/Contents/Resources/"; fi

codesign --force --sign - "$app/Contents/Frameworks/NanaZip.Core.so" 2>/dev/null
codesign --force --sign - "$app/Contents/Helpers/nanazip" 2>/dev/null
codesign --force --sign - "$app" 2>/dev/null
echo "$app"

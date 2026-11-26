#!/bin/sh
# Builds an .icns from a 1024 px PNG.
# usage: make-icns.sh <source.png> <content size in the 1024 canvas> <out.icns>
# The artwork is only scaled and given a transparent margin: the NanaZip logo
# is licensed CC BY-ND 4.0, which does not allow altered versions.
set -eu
src=$1
content=$2
out=$3
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
sips -Z "$content" "$src" --out "$work/master.png" >/dev/null
sips -p 1024 1024 "$work/master.png" >/dev/null
set=$work/icon.iconset
mkdir "$set"
for size in 16 32 128 256 512; do
  sips -z $size $size "$work/master.png" --out "$set/icon_${size}x${size}.png" >/dev/null
  double=$((size * 2))
  sips -z $double $double "$work/master.png" --out "$set/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$set" -o "$out"

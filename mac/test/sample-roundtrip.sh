#!/bin/sh
# Extracts each sample archive with the native build and compares the result
# byte for byte with the directory the archive was made from.
# usage: sample-roundtrip.sh <nanazip> <dir holding in/ and *.7z>
set -eu
bin=$1
dir=$2
fail=0
for a in "$dir"/*.7z; do
  out="$dir/out-$(basename "$a" .7z)"
  rm -rf "$out"
  if "$bin" t -bso0 -bsp0 "$a" && "$bin" x -bso0 -bsp0 -o"$out" "$a" && diff -r "$dir/in" "$out"; then
    echo "ok   $(basename "$a")"
  else
    echo "FAIL $(basename "$a")"
    fail=1
  fi
done
exit $fail

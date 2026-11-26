#!/bin/sh
# Creates archives with the native engine and extracts them with a reference
# 7-Zip ZS build in Docker, comparing the result byte for byte with the source.
# usage: create-roundtrip.sh <engine-probe> <module dir> <linux 7zz> <source dir> <work dir under /Users>
set -eu
probe=$1
modules=$2
oracle=$(cd "$(dirname "$3")" && pwd)/$(basename "$3")
source=$(cd "$4" && pwd)
work=$5
rm -rf "$work"
mkdir -p "$work"
work=$(cd "$work" && pwd)
name=$(basename "$source")

# make <password or -> <archive> <format> [name=value]...
make() {
  password=$1; archive=$2; format=$3; shift 3
  if [ "$password" = - ]; then
    env -u NZ_PASSWORD "$probe" "$modules" "$work/$archive" create "$format" "$source" "$@"
  else
    env NZ_PASSWORD="$password" "$probe" "$modules" "$work/$archive" create "$format" "$source" "$@"
  fi > "$work/$archive.log" || { cat "$work/$archive.log"; echo "FAIL  create $archive"; exit 1; }
}
make - zstd.7z 7z 0=zstd x=5
make - lzma2.7z 7z 0=lzma2 x=5
make - ppmd.7z 7z 0=ppmd
make - store.7z 7z x=0
make secret encrypted-names.7z 7z 0=zstd he=on
make - deflate.zip zip m=Deflate
make - zstd.zip zip m=ZSTD
make secret aes.zip zip em=AES256
make - plain.tar tar

docker run --rm -v "$oracle":/7zz:ro -v "$work":/w -v "$source":/src:ro debian:stable-slim sh -uc '
  fail=0
  for a in /w/*.7z /w/*.zip /w/*.tar; do
    out=/tmp/out-$(basename "$a")
    if /7zz x -bso0 -bsp0 -psecret -o"$out" "$a" && diff -r /src "$out/'"$name"'"; then
      echo "ok    $(basename "$a") extracts identically with the reference 7-Zip ZS: $(/7zz l -slt -psecret "$a" | sed -n "s/^Method = //p" | sort -u | grep . | tr "\n" "," | sed "s/,$//")"
    else
      echo "FAIL  $(basename "$a")"; fail=1
    fi
  done
  exit $fail'

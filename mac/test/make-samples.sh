#!/bin/sh
# Builds small ZSTD .7z samples with a reference 7-Zip ZS build, which only
# exists for Linux, so it runs in Docker. The native build must never create
# its own test inputs.
# usage: make-samples.sh <linux 7zz from 7-Zip ZS> <output dir under /Users>
set -eu
oracle=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
dir=$2
rm -rf "$dir"
mkdir -p "$dir/in/sub"
dir=$(cd "$dir" && pwd)
cp /bin/ls "$dir/in/ls-macho-arm64"
cp "$oracle" "$dir/in/7zz-elf-aarch64"
head -c 3000000 /dev/urandom > "$dir/in/sub/random.bin"
awk 'BEGIN { for (i = 0; i < 200000; i++) print "line", i, "the quick brown fox 中文测试" }' > "$dir/in/sub/text.txt"
: > "$dir/in/empty.txt"
docker run --rm -v "$oracle":/7zz:ro -v "$dir":/s debian:stable-slim sh -euc '
  cd /s/in
  /7zz a -bso0 -m0=ARM64 -m1=zstd -mx=5 /s/arm64-zstd.7z .
  /7zz a -bso0 -m0=zstd -mx=3 -ms=off /s/zstd-nonsolid.7z .
  /7zz a -bso0 -m0=BCJ -m1=ARM -m2=zstd /s/chain.7z .
'

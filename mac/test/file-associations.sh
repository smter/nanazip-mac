#!/bin/sh
# Checks that registering the app offers it for every archive extension and
# does not change the default app of any extension that already had one.
# This unregisters and re-registers the app with LaunchServices, and leaves it
# registered.
# usage: file-associations.sh <NanaZip.app> <launch-services tool>
set -eu
app=$(cd "$1" && pwd)
tool=$2
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
extensions="7z zip rar tar gz tgz bz2 tbz2 xz txz lzma z cpio cab msi iso dmg rpm deb arj lzh jar xar \
zst zstd tzst tzstd lz wim swm esd squashfs sfs vhd vhdx vmdk qcow qcow2 chm 001"
before=$(mktemp)
after=$(mktemp)
trap 'rm -f "$before" "$after"' EXIT

"$lsregister" -u "$app" >/dev/null 2>&1 || true
"$tool" "$app" $extensions > "$before"
"$lsregister" -f "$app"
"$tool" "$app" $extensions > "$after"

fail=0
while IFS="$(printf '\t')" read -r ext was _; do
  line=$(grep "^$ext$(printf '\t')" "$after")
  now=$(echo "$line" | cut -f2)
  offered=$(echo "$line" | cut -f3)
  if [ "$offered" != yes ]; then
    echo "FAIL  .$ext: not offered under Open With"; fail=1
  elif [ "$was" != none ] && [ "$was" != "$now" ]; then
    echo "FAIL  .$ext: default app changed from $was to $now"; fail=1
  else
    echo "ok    .$ext: offered; default app $was -> $now"
  fi
done < "$before"
exit $fail

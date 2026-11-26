#!/bin/sh
# Creates build/src: a checkout of the pinned NanaZip submodule commit with
# mac/patches applied. Rerunning resets it to that state.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
src="$root/build/src"
pin=$(git -C "$root" ls-tree HEAD NanaZip | awk '{print $3}')
if [ ! -e "$src/.git" ]; then
  mkdir -p "$root/build"
  git -C "$root/NanaZip" worktree add --detach "$src" "$pin"
fi
git -C "$src" checkout -q --detach "$pin"
git -C "$src" reset -q --hard
git -C "$src" clean -qfd
for p in "$root"/mac/patches/*.patch; do
  [ -e "$p" ] || continue
  git -C "$src" apply --whitespace=nowarn "$p"
  echo "applied $(basename "$p")"
done

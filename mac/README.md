# NanaZip on macOS: command line build

Builds two files from the NanaZip submodule with clang:

- `build/mac/bin/nanazip` is the console front end (`NanaZip.Universal.Console` on Windows).
- `build/mac/bin/NanaZip.Core.so` is the codec and archive-format module (`NanaZip.Core.dll` on Windows). The front end loads it from its own directory.

## Build

```sh
git submodule update --init
mac/prepare-src.sh        # build/src = pinned NanaZip commit + mac/patches
make -C mac -j            # about 10 seconds on an M-series Mac
```

Rerun `mac/prepare-src.sh` after changing a patch or moving the submodule pin. It resets `build/src`, so do not keep unsaved edits there.

## Test

```sh
mac/test/make-samples.sh <linux 7zz from 7-Zip ZS> build/sample   # needs Docker
mac/test/sample-roundtrip.sh build/mac/bin/nanazip build/sample
```

`make-samples.sh` creates the archives with a reference 7-Zip ZS build so the native build never tests itself against its own output.

## How it is put together

- **Source lists come from the upstream `.vcxproj` files.** The Makefile reads their `<ClCompile Include>` entries, drops four Windows-only files, and adds the two POSIX-only files upstream 7-Zip's `makefile.gcc` adds.
- **`mac/patches` is a patch queue over the submodule.** `0001` restores three POSIX files NanaZip removed from its 7-Zip 26.06 trees. `0002` fixes the places where NanaZip's own modifications assumed Windows.
- **`mac/shim/K7Base.{h,cpp}`** stands in for NanaZip's Windows policy layer. Every policy answers "allowed", which is what Windows does when no policy key is set.
- **Zstandard, LZ4 and xxHash are linked into `NanaZip.Core.so`.** On Windows they come from `NanaZip.Codecs.dll`, which is not ported yet.

## Not ported yet

`NanaZip.Codecs` (extra hashes and archive formats) and `NanaZip.ZS.Codecs` (Brotli, LZ4, LZ5, Lizard, Fast-LZMA2 coders). Archives using those coders fail with "Unsupported Method".

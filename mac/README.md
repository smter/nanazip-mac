# NanaZip for macOS

A native Mac app and command line built from the NanaZip submodule.

## Build

Needs the Xcode Command Line Tools (clang, Swift 6). Xcode itself is not required.

```sh
git submodule update --init
mac/build-app.sh          # writes build/mac/NanaZip.app
open build/mac/NanaZip.app
```

The first build takes about a minute. The app is signed ad hoc, which is enough to run it on the Mac that built it.

The command line is inside the app at `Contents/Helpers/nanazip`, and also at `build/mac/bin/nanazip`. It takes the same arguments as `7z`.

## Check

```sh
mac/check.sh <an archive> <a folder inside it> <linux 7zz from 7-Zip ZS>
```

This needs Docker: the third argument is a reference 7-Zip ZS build for Linux, used to create the test archives and to extract what the native engine creates, so the port is never checked only against itself. The first two arguments name a large real archive to browse and a folder in it that holds both files and folders.

The script prints the number of checks that passed, writes the full log to `build/check.log`, and renders the app's windows in each state to `build/ui`. Those renders are how appearance is reviewed without a screen: the windows are drawn off screen in their inactive state.

It also registers the app with LaunchServices, which makes NanaZip appear under Open With in Finder. To undo that, run `lsregister -u` on the app (the tool is in the LaunchServices framework's `Support` folder).

## Layout

| Path | What it is |
|---|---|
| `Makefile`, `prepare-src.sh`, `patches/`, `shim/` | Builds the engine. Source lists are read from the upstream `.vcxproj` files. `patches` is a patch queue applied to a checkout of the submodule in `build/src`. |
| `engine/` | `NanaZipEngine.h`: a C interface over the engine for the app. Open, list, extract, test and create, with callbacks for password, progress, overwrite and failures. |
| `app/Sources/NanaZipKit` | Swift model with no UI: `Archive`, `ArchiveTree`, `ArchiveWriter`, and `ArchiveFormat`, the table of what each writable format supports. |
| `app/Sources/NanaZipUI` | `ArchiveSession` and `CreationSession` hold everything a window shows. The SwiftUI views read and write only those, which is why `nanazip-ui-check` can drive the app without a mouse. AppKit owns windows, menus and panels. |
| `app/Resources` | Info.plist and icon generators, translations, and `check-localization.py`. |
| `test/` | The scripts `check.sh` runs. |

## How the engine build works

- **`patches/0001`** restores three POSIX files that NanaZip removed from its 7-Zip 26.06 trees.
- **`patches/0002`** fixes the places where NanaZip's own modifications assumed Windows.
- **`shim/K7Base`** stands in for NanaZip's Windows policy layer. Every policy answers "allowed", which is what Windows does when no policy is set.
- **Zstandard, LZ4 and xxHash are linked into `NanaZip.Core.so`.** On Windows they come from `NanaZip.Codecs.dll`.

After moving the submodule pin or editing a patch, rerun `mac/prepare-src.sh`. It resets `build/src`, so do not keep unsaved edits there.

## Not ported

- `NanaZip.Codecs` (extra hash algorithms and a few archive formats) and `NanaZip.ZS.Codecs` (Brotli, LZ4, LZ5, Lizard and Fast-LZMA2 coders). Archives that use those coders report "Unsupported compression method".
- Changing an existing archive, split volumes and self-extracting archives.
- Finder extensions, Developer ID signing and notarization.

## Licences

NanaZip is MIT, 7-Zip code is under the 7-Zip licence, and bundled libraries keep their own. The app icon and archive icon are the NanaZip logo by Shomnipotence under CC BY-ND 4.0, used unmodified apart from scaling.

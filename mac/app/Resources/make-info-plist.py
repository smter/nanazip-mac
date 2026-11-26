#!/usr/bin/env python3
"""Writes the app's Info.plist.

usage: make-info-plist.py <version a.b.c.d> <out>
"""
import plistlib
import sys

version, out = sys.argv[1:3]

# Types macOS already knows by a uniform type identifier.
SYSTEM_TYPES = [
    "org.7-zip.7-zip-archive", "public.zip-archive", "com.rarlab.rar-archive",
    "public.tar-archive", "org.gnu.gnu-zip-archive", "org.gnu.gnu-zip-tar-archive",
    "public.bzip2-archive", "public.tar-bzip2-archive", "org.tukaani.xz-archive",
    "org.tukaani.tar-xz-archive", "org.tukaani.lzma-archive", "public.z-archive",
    "public.cpio-archive", "com.microsoft.cab", "com.microsoft.msi-installer",
    "public.iso-image", "com.apple.disk-image-udif", "com.redhat.rpm-archive",
    "org.debian.deb-archive", "cx.c3.arj-archive", "cx.c3.lha-archive",
    "com.sun.java-archive", "com.apple.xar-archive",
]

# Formats the engine reads that macOS has no identifier for. They are claimed
# by extension. Declaring identifiers for them would make this app the only
# claimant of each new identifier, and so the default app, displacing whatever
# opens those files today.
OTHER_EXTENSIONS = [
    "zst", "zstd", "tzst", "tzstd", "lz", "wim", "swm", "esd", "squashfs", "sfs",
    "vhd", "vhdx", "vmdk", "qcow", "qcow2", "chm", "001",
]
PREFIX = "io.github.nanazip-mac."

info = {
    "CFBundleDevelopmentRegion": "en",
    "CFBundleExecutable": "NanaZip",
    "CFBundleIconFile": "NanaZip",
    "CFBundleIdentifier": PREFIX + "NanaZip",
    "CFBundleInfoDictionaryVersion": "6.0",
    "CFBundleName": "NanaZip",
    "CFBundlePackageType": "APPL",
    "CFBundleShortVersionString": ".".join(version.split(".")[:2]),
    "CFBundleVersion": version,
    "LSApplicationCategoryType": "public.app-category.utilities",
    "LSMinimumSystemVersion": "14.0",
    "NSHighResolutionCapable": True,
    "NSHumanReadableCopyright": "© M2-Team and Contributors. macOS port.",
    "NSPrincipalClass": "NSApplication",
    # Alternate: listed under Open With without taking a type over from the
    # app that opens it today.
    "CFBundleDocumentTypes": [{
        "CFBundleTypeName": "Archive",
        "CFBundleTypeRole": "Viewer",
        "CFBundleTypeIconFile": "ArchiveFile",
        "LSHandlerRank": "Alternate",
        "LSItemContentTypes": SYSTEM_TYPES,
    }, {
        "CFBundleTypeName": "Archive",
        "CFBundleTypeRole": "Viewer",
        "CFBundleTypeIconFile": "ArchiveFile",
        "LSHandlerRank": "Alternate",
        "CFBundleTypeExtensions": OTHER_EXTENSIONS,
    }],
}

with open(out, "wb") as f:
    plistlib.dump(info, f)

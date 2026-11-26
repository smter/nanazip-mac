#!/usr/bin/env python3
"""Checks an extracted tree against the CRC32, size and path of every entry in
the archive's own header.

usage: verify-extract.py <nanazip> <archive> <extracted dir>
"""
import os
import subprocess
import sys
import zlib

nanazip, archive, root = sys.argv[1:4]
listing = subprocess.run(
    [nanazip, "l", "-slt", "-sccUTF-8", archive],
    check=True, capture_output=True, text=True,
).stdout.split("----------\n", 1)[1]

entries = []
for block in listing.strip().split("\n\n"):
    fields = dict(line.split(" = ", 1) for line in block.splitlines() if " = " in line)
    if "Path" in fields:
        entries.append(fields)

dirs = [e for e in entries if "D" in e.get("Attributes", "")]
files = [e for e in entries if "D" not in e.get("Attributes", "")]
problems = []


def crc_of(path):
    crc = 0
    with open(path, "rb") as f:
        while chunk := f.read(1 << 20):
            crc = zlib.crc32(chunk, crc)
    return crc


for e in dirs:
    if not os.path.isdir(os.path.join(root, e["Path"])):
        problems.append(f"missing dir   {e['Path']}")

total = 0
for e in files:
    path = os.path.join(root, e["Path"])
    if not os.path.isfile(path):
        problems.append(f"missing file  {e['Path']}")
        continue
    size = os.path.getsize(path)
    total += size
    if size != int(e["Size"]):
        problems.append(f"size mismatch {e['Path']}: {size} != {e['Size']}")
    elif e.get("CRC") and crc_of(path) != int(e["CRC"], 16):
        problems.append(f"crc mismatch  {e['Path']}")
    elif not e.get("CRC") and size != 0:
        problems.append(f"no crc stored {e['Path']}")

expected = {os.path.normpath(e["Path"]) for e in entries}
extra = []
for base, dirnames, filenames in os.walk(root):
    for name in dirnames + filenames:
        rel = os.path.relpath(os.path.join(base, name), root)
        if rel not in expected:
            extra.append(rel)
problems += [f"not in archive {p}" for p in extra]

print(f"archive: {len(files)} files, {len(dirs)} folders")
print(f"checked: {len(files)} files, {total} bytes, crc32 compared for {sum(1 for e in files if e.get('CRC'))}")
for p in problems[:50]:
    print(p)
print("OK" if not problems else f"FAILED: {len(problems)} problems")
sys.exit(1 if problems else 0)

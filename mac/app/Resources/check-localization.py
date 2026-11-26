#!/usr/bin/env python3
"""Checks a Localizable.strings file against the text the app can show.

The keys must be exactly the localized strings the Swift compiler found
(-emit-localized-strings) plus the engine messages marked NZ_TEXT, and each
translation must use the same number of placeholders as its key.

usage: check-localization.py <stringsdata dir> <engine .cpp> <Localizable.strings>
"""
import glob
import json
import os
import re
import sys

stringsdata, engine, strings = sys.argv[1:4]

wanted = set()
for path in glob.glob(os.path.join(stringsdata, "*.stringsdata")):
    with open(path) as f:
        data = json.load(f)
    if not os.path.exists(data["source"]):
        continue
    for entries in data.get("tables", {}).values():
        wanted.update(entry["key"] for entry in entries)
with open(engine) as f:
    wanted.update(json.loads('"' + text + '"') for text in re.findall(r'NZ_TEXT\("((?:[^"\\]|\\.)*)"\)', f.read()))

translated = {}
with open(strings, encoding="utf-8") as f:
    for key, value in re.findall(r'^"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)";$', f.read(), re.M):
        translated[json.loads('"' + key + '"')] = json.loads('"' + value + '"')

problems = [f"missing translation: {key!r}" for key in sorted(wanted - translated.keys())]
problems += [f"translation for text the app no longer shows: {key!r}" for key in sorted(translated.keys() - wanted)]
for key, value in translated.items():
    if len(re.findall(r"%(?:\d+\$)?@", key)) != len(re.findall(r"%(?:\d+\$)?@", value)):
        problems.append(f"placeholder count differs: {key!r} -> {value!r}")
    if not value.strip():
        problems.append(f"empty translation: {key!r}")

for problem in problems:
    print("FAIL ", problem)
print(f"ok    {len(translated)} strings translated, none missing or stale" if not problems else f"{len(problems)} problems")
sys.exit(1 if problems else 0)

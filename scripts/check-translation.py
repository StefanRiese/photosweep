#!/usr/bin/env python3
"""Compares the texts that the Swift compiler found in the code with the German translation. Needs a Mac.

Usage: check-translation.py FOLDER, with the .stringsdata files of swiftc -emit-localized-strings.
"""
import json
import plistlib
import re
import subprocess
import sys
from pathlib import Path

support = Path(__file__).resolve().parent.parent / "Support/de.lproj"
used = set()
for file in Path(sys.argv[1]).glob("*.stringsdata"):
    for entries in json.loads(file.read_text())["tables"].values():
        used |= {entry["key"] for entry in entries}
used.discard("")

german = json.loads(subprocess.check_output(
    ["plutil", "-convert", "json", "-o", "-", support / "Localizable.strings"]))
plural = plistlib.loads((support / "Localizable.stringsdict").read_bytes())


def placeholders(text):
    return re.findall(r"%(?:\d+\$)?(?:lld|@|lf)", text)


problems = [f"not translated: {key!r}" for key in sorted(used - german.keys() - plural.keys())]
problems += [f"no longer used: {key!r}" for key in sorted((german.keys() | plural.keys()) - used)]
problems += [f"other placeholders: {key!r}" for key, text in german.items() if placeholders(key) != placeholders(text)]
if not used:
    problems.append("no texts found, is the folder right?")
print("\n".join(problems) or f"All {len(used)} texts are translated.")
sys.exit(bool(problems))

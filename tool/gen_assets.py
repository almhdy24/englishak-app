#!/usr/bin/env python3
"""Regenerates the `assets:` list in pubspec.yaml from assets/ (Flutter does not recurse into folders).
assets/packs/*  → every flavor (all three books are bundled: the app must work fully offline)
Run after copying new packs:  python3 tool/gen_assets.py"""
import os, re
from pathlib import Path
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
def dirs(base):
    out = []
    for d, sub, files in sorted(os.walk(os.path.join(root, base))):
        sub.sort()
        if files: out.append(os.path.relpath(d, root).replace(os.sep, '/') + '/')
    return out
catalog = Path(root).parent / 'englishak/public/assets/studio/activities.json'
if catalog.is_file():
    (Path(root) / 'assets/studio/activities.json').write_bytes(catalog.read_bytes())
shared = Path(root).parent / 'englishak/public/assets/effects'
if shared.is_dir():
    for file in shared.iterdir():
        if file.is_file():
            (Path(root) / 'assets/effects' / file.name).write_bytes(file.read_bytes())
lines = ['  assets:', '    - assets/keys/', '    - assets/field/', '    - assets/studio/', '    - assets/effects/']
lines += [f'    - {d}' for d in dirs('assets/packs')]
p = os.path.join(root, 'pubspec.yaml')
s = open(p, encoding='utf-8').read()
s = re.sub(r'  assets:\n(?:    .*\n|      .*\n)+', '\n'.join(lines) + '\n', s, count=1)
open(p, 'w', encoding='utf-8').write(s)
print(len(lines) - 1, 'asset folders')

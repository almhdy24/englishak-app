#!/usr/bin/env python3
"""Regenerates the `assets:` list in pubspec.yaml from assets/ (Flutter does not recurse into folders).
assets/packs/*        → every flavor
assets/packs_extra/*  → only the `all` flavor (all books bundled)
Run after copying new packs:  python3 tool/gen_assets.py"""
import os, re
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
def dirs(base):
    out = []
    for d, sub, files in sorted(os.walk(os.path.join(root, base))):
        sub.sort()
        if files: out.append(os.path.relpath(d, root).replace(os.sep, '/') + '/')
    return out
lines = ['  assets:', '    - assets/keys/']
lines += [f'    - {d}' for d in dirs('assets/packs')]
lines += [f'    - path: {d}\n      flavors: [all]' for d in dirs('assets/packs_extra')]
p = os.path.join(root, 'pubspec.yaml')
s = open(p, encoding='utf-8').read()
s = re.sub(r'  assets:\n(?:    .*\n|      .*\n)+', '\n'.join(lines) + '\n', s, count=1)
open(p, 'w', encoding='utf-8').write(s)
print(len(lines) - 1, 'asset folders')

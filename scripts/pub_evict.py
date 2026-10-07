#!/usr/bin/env python3
"""Evict pub-cache package versions not referenced by any project lockfile.
Disk War proven approach (v4.6.2): keep only what pubspec.lock files need."""
import os, re, shutil, sys

CACHE = os.path.expanduser('~/.pub-cache/hosted/pub.dev')
LOCKS = []
for root, dirs, files in os.walk('/home/z/my-project/reelzo'):
    dirs[:] = [d for d in dirs if d not in ('.dart_tool', 'build')]
    if 'pubspec.lock' in files:
        LOCKS.append(os.path.join(root, 'pubspec.lock'))
if not LOCKS:
    sys.exit('no lockfile found')

keep = set()
for lk in LOCKS:
    txt = open(lk, encoding='utf-8').read()
    for m in re.finditer(r'^\s{2}([a-z0-9_]+):\s*$|^\s+version:\s*"([^"]+)"', txt, re.M):
        pass
    # simpler: block parse
    cur = None
    for line in open(lk, encoding='utf-8'):
        m = re.match(r'^  ([a-z0-9_]+):\s*$', line)
        if m:
            cur = m.group(1)
            continue
        m = re.match(r'^\s+version:\s*"([^"]+)"', line)
        if m and cur:
            keep.add(f'{cur}-{m.group(1)}')
            cur = None

freed = 0
for name in sorted(os.listdir(CACHE)):
    if name.endswith(('.tar.gz',)) or name not in keep:
        p = os.path.join(CACHE, name)
        if os.path.isdir(p):
            total = 0
            for r, d, fs in os.walk(p):
                for f in fs:
                    try:
                        total += os.path.getsize(os.path.join(r, f))
                    except OSError:
                        pass
            shutil.rmtree(p, ignore_errors=True)
            freed += total
print(f'kept {len(keep)} locked versions, freed {freed/1024/1024:.0f}MB')

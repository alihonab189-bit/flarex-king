#!/usr/bin/env python3
"""Repackage the FLAREX source code zip for delivery (v1.9.0)."""
import os, zipfile, time

ROOT = '/home/z/my-project/reelzo'
OUT = '/home/z/my-project/download/flarex_source_code.zip'
SKIP_DIRS = {'build', '.dart_tool', '.gradle', '__pycache__', '.idea',
             '.flutter-plugins', '.flutter-plugins-dependencies', '.metadata'}
SKIP_EXT = {'.log', '.hprof', '.idsig'}

count = 0
with zipfile.ZipFile(OUT, 'w', zipfile.ZIP_DEFLATED, compresslevel=6) as z:
    for dirpath, dirnames, filenames in os.walk(ROOT):
        dirnames[:] = [d for d in dirnames if d not in SKIP_DIRS]
        for f in filenames:
            p = os.path.join(dirpath, f)
            ext = os.path.splitext(f)[1]
            if ext in SKIP_EXT:
                continue
            arc = os.path.join('reelzo', os.path.relpath(p, ROOT))
            try:
                z.write(p, arc)
                count += 1
            except (OSError, PermissionError) as e:
                print('skip', p, e)
print('zipped', count, 'files ->', OUT)
print('size: %.1f MB' % (os.path.getsize(OUT) / 1e6))

#!/usr/bin/env python3
"""Delete pub-cache hosted versions not referenced by the project's package_config.json."""
import json, os, shutil, sys

PC = "/home/z/my-project/reelzo/.dart_tool/package_config.json"
PUBCACHE = "/home/z/.pub-cache/hosted/pub.dev"

cfg = json.load(open(PC))
used = set()
for p in cfg.get("packages", []):
    root = p.get("rootUri", "")
    # rootUri like: ../../../.pub-cache/hosted/pub.dev/uuid-4.5.1  or file:///...
    name_ver = os.path.basename(root)
    if "-" in name_ver:
        used.add(name_ver)

freed = 0
removed = []
for d in sorted(os.listdir(PUBCACHE)):
    if d in used:
        continue
    path = os.path.join(PUBCACHE, d)
    size = 0
    for root, _, files in os.walk(path):
        for f in files:
            try:
                size += os.path.getsize(os.path.join(root, f))
            except OSError:
                pass
    shutil.rmtree(path, ignore_errors=True)
    freed += size
    removed.append(f"{d} ({size/1e6:.0f}M)")

print(f"Removed {len(removed)} unused package versions, freed {freed/1e6:.0f}M total")
for r in removed:
    print("  -", r)

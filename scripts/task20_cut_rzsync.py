#!/usr/bin/env python3
"""Task 20 helper — delete the mesh inbound-delivery chain from rz_sync.dart.

Ranges are ORIGINAL 1-based inclusive coordinates, deleted BOTTOM-UP so
lower ranges stay valid. Verified against the live file before cutting.
"""
import sys

P = '/home/z/my-project/reelzo/lib/data/services/rz_sync.dart'

# (start, end, expected_first_snippet, expected_last_snippet)
RANGES = [
    # Shifted -13 (after the _onChatAck cut); verified live:
    (2260, 2280, 'Future<void> _deliverNotification(', '}'),
    (2134, 2258, 'Future<void> _onChatMeta(', '}'),
    (1728, 2088, 'Future<void> _deliver(Map<String, dynamic> env) async {', '}'),
    (1711, 1724, '// v4.4.0 SMART REPORT', 'RzMesh.I.broadcastEnvelope(env);'),
]

with open(P, encoding='utf-8') as f:
    lines = f.readlines()

total_before = len(lines)
for start, end, first, last in RANGES:
    s, e = start - 1, end  # to 0-based slice
    seg = lines[s:e]
    assert first in seg[0], f'range {start}-{end}: first line mismatch: {seg[0]!r}'
    assert seg[-1].rstrip().endswith(last) or last in seg[-1], \
        f'range {start}-{end}: last line mismatch: {seg[-1]!r}'
    del lines[s:e]
    print(f'deleted {start}-{end} ({end - start + 1} lines)')

with open(P, 'w', encoding='utf-8') as f:
    f.writelines(lines)
print(f'{total_before} -> {len(lines)} lines')

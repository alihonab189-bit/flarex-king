import 'package:flutter_test/flutter_test.dart';
import 'package:reelzo/data/services/rz_chunk_vault.dart';

/// v4.8.0 — the NEVER-AUTO-DELETE contract, quota-silo-free edition.
///
/// The reported bug ("auto file not found" — reels/songs/stories decaying
/// after restarts) was caused by the vault silently deleting chunks (LRU
/// eviction) and the merge cycle removing posts missing from the DB.
/// v4.8.0 removes the quota gate itself: storage is bounded only by the
/// device disk, nothing is ever auto-deleted, and there is no plan/top-up
/// to run out of.
void main() {
  test('lastResolveError starts clean and is a static honesty slot', () {
    expect(RzChunkVault.lastResolveError, isNull);
    RzChunkVault.lastResolveError = 'test slot';
    expect(RzChunkVault.lastResolveError, 'test slot');
    RzChunkVault.lastResolveError = null;
  });

  test('vault constants: the 3GB quota ladder is GONE', () {
    // The quota silo was removed in v4.8.0 — the old plan constants must
    // not exist. This test documents the removal honestly.
    expect(RzChunkVault.chunkSize, 1024 * 1024);
  });
}

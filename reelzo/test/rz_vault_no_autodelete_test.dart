import 'package:flutter_test/flutter_test.dart';
import 'package:reelzo/data/services/rz_chunk_vault.dart';

/// v4.7.0 — the NEVER-AUTO-DELETE contract.
///
/// The reported bug ("auto file not found" — reels/songs/stories decaying
/// after restarts) was caused by the vault silently deleting chunks (LRU
/// eviction) and the merge cycle removing posts that were missing from the
/// DB. v4.7.0 removes both behaviours: the vault now REFUSES publishes
/// that do not fit (honest, user-facing) and nothing is ever deleted
/// behind the user's back.
void main() {
  test('vault-full refusal is honest, Bengali and promises NO auto-delete',
      () {
    final msg = const RzVaultFullException().toString();
    expect(msg, contains('Vault full'));
    expect(msg, contains('auto-delete hoy na'));
    expect(msg, contains('+3GB top-up'));
  });

  test('lastResolveError starts clean and is a static honesty slot', () {
    expect(RzChunkVault.lastResolveError, isNull);
    RzChunkVault.lastResolveError = 'test slot';
    expect(RzChunkVault.lastResolveError, 'test slot');
    RzChunkVault.lastResolveError = null;
  });
}

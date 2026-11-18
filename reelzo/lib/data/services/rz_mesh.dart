import 'dart:async';

/// v4.8.0 — MESH REMOVED (user directive).
///
/// The old RzMesh (UDP discovery + TCP gossip + relay + outbox) is GONE.
/// This file remains only as a silent no-op stub so the 20+ call sites in
/// the sync engine, repositories and screens compile unchanged. Every
/// send/broadcast/request is swallowed — data stays on the device it was
/// created on. No sockets are opened, no ports are bound, nothing leaks.
class RzMesh {
  RzMesh._();
  static final RzMesh I = RzMesh._();

  /// Kept for API compatibility — nothing listens on it any more.
  static const int discoveryPort = 0;
  static const int dataPort = 0;

  final StreamController<MeshEvent> _events =
      StreamController<MeshEvent>.broadcast();

  /// Peer table — permanently empty. Presence falls back to the local
  /// heartbeat only.
  final Map<String, MeshPeer> peers = {};

  int bytesIn = 0;
  int bytesOut = 0;

  /// Inbound delivery hook — retained so [RzSync] wiring compiles; the
  /// callback can never fire because nothing is received.
  static void Function(Map<String, dynamic> env)? deliveryHook;
  static void Function(String chatId, String mid)? chatAckHook;

  /// Always false — the mesh engine no longer exists.
  bool get started => false;

  /// Live link count — always zero.
  int get linkCount => 0;

  Stream<MeshEvent> get events => _events.stream;

  Future<void> start({
    required String nodeId,
    required String name,
    required String handle,
  }) async {
    // No-op: the mesh was removed. Nothing boots, nothing binds.
  }

  Future<void> updateIdentity(String name, String handle) async {}

  Future<void> stop() async {}

  void reconnect(String nodeId) {}

  void flushOutboxNow() {}

  /// Outgoing send — swallowed. Returns true ("accepted") so legacy
  /// outbox bookkeeping (sendTo(...).then((sent) ...)) treats it as
  /// delivered and never queues a retry for a network that is gone.
  Future<bool> sendTo(String uid, Map<String, dynamic> env) async => true;

  /// Outgoing broadcast — swallowed. The envelope never leaves the device.
  void broadcastEnvelope(Map<String, dynamic> env) {}

  /// Chunk pull request — swallowed (local vault only).
  void requestManifestChunks(Map manifest) {}

  Future<void> fetchMissingChunks(Map manifest) async {}

  Future<void> addManualPeer(String ip) async {}

  static void wireDelivery(void Function(Map<String, dynamic>)? fn) {
    deliveryHook = fn;
  }

  static void wireChatAck(void Function(String chatId, String mid)? fn) {
    chatAckHook = fn;
  }

  static void wireChunkStore({
    required dynamic store,
    required dynamic has,
    required dynamic file,
  }) {
    // No-op: no peer will ever request a chunk.
  }
}

/// Minimal event shell — nothing emits it any more.
class MeshEvent {
  final String kind;
  final String peerId;
  const MeshEvent({this.kind = '', this.peerId = ''});
}

/// Peer record stub — kept for API parity; the map is always empty so
/// nothing ever reads these fields.
class MeshPeer {
  final String id;
  final String name;
  final String handle;
  final DateTime lastSeen;
  // Non-const: the fallback value comes from a factory call. No call site
  // ever constructs a MeshPeer (the peer map is permanently empty).
  MeshPeer({
    required this.id,
    required this.name,
    this.handle = '',
    DateTime? lastSeen,
  }) : lastSeen = lastSeen ?? DateTime.fromMillisecondsSinceEpoch(0);
  bool get linked => false;
}

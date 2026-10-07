import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'rz_chunk_vault.dart';
import 'rz_crypto.dart';
import 'rz_guard.dart';
import 'rz_node_db.dart';
import 'rz_id.dart';
import 'rz_paths.dart';
import 'rz_referral.dart';
import 'rz_router.dart';

/// FLAREX NET — the mesh network.
///
/// No internet, no server, no Firebase. Devices running FLAREX KING find
/// each other on the local network and become one distributed system:
///
///  DISCOVERY  UDP broadcast beacons on :47777 (every 3s) announce the
///             node — name, handle, FLAREX address, TCP port.
///  LINKS      Direct TCP connections on :47778. Newline-JSON envelopes
///             with a per-link key handshake.
///  GOSSIP     On every link open (and each 30s cycle) peers exchange
///             content summaries → missing objects are pulled → the 3GB
///             vault fetches any chunks it is missing from the peer.
///  ROUTING    Every envelope destined to another node goes through
///             [RzRouter]: DIRECT over a neighbour link, RELAYed through a
///             mutual peer (TTL-limited, dedupe by envelope id), or QUEUEd
///             in a persistent store-and-forward outbox.
///  MEDIA      Chunk requests/transfer over the same links — reels travel
///             through the mesh as 1MB verified chunks.
///
/// Everything the Router screen shows (peers, RTT, hops, decisions) is
/// measured from these real sockets.
class RzMesh {
  RzMesh._();
  static final RzMesh I = RzMesh._();

  static const int discoveryPort = 47777;
  static const int dataPort = 47778;
  static const int protoVersion = 1;

  RawDatagramSocket? _udp;
  ServerSocket? _server;
  Timer? _beaconTimer;
  Timer? _gossipTimer;
  Timer? _pingTimer;
  Timer? _outboxTimer;
  Timer? _internetTimer; // v4.6.0 internet dial cycle
  bool _started = false;

  String _myId = '';
  String _myName = 'FLAREX user';
  String _myHandle = '';

  final Map<String, MeshPeer> peers = {}; // nodeId → peer (discovered)
  final Map<String, _Link> _links = {}; // nodeId → live TCP link
  final Set<String> _seenEnvelopes = {};
  final List<String> _seenOrder = [];
  final _rng = Random.secure();

  // v4.4.0 CHAIN SIGNATURES — content signatures prove an envelope's
  // integrity AND kill routing loops: when the same CONTENT arrives again
  // through another path, the AI sees the repeated signature and drops it
  // (the old dedupe only covered envelope ids; loops that REGENERATE ids
  // slipped through). Ring buffer keeps memory bounded.
  final Set<String> _seenSigs = {};
  final List<String> _sigOrder = [];
  int loopDrops = 0;
  int badSigDrops = 0;

  // v4.4.0 CHAIN TIME — peers stamp envelopes with their clock; the offset
  // sample per peer feeds the agent's chain-average time (a wrong local
  // clock stops corrupting ordering of messages across the chain).
  final Map<String, List<int>> _clockSamples = {};

  // v4.4.0 BATTERY/THERMAL REST — set by the Smart AI Agent when the phone
  // is below 20% battery or running hot. The device stops RELAYING for
  // others (its own traffic still flows) — exactly the “delay” policy:
  // the agent does not burn a weak phone as a router.
  bool relayPaused = false;
  String relayPauseReason = '';

  // v4.4.0 FLAREX BOX — a tower-grade relay device (solar-powered FLAREX
  // Box). Beacons announce it; the router screen badges it; boxes are the
  // preferred relay when present. Real boxes set this once at boot.
  bool thisDeviceIsBox = false;

  /// v4.4.0 — median clock offset (peer-claimed ts − local now) in ms.
  /// Negative = our clock runs AHEAD of the chain.
  int chainOffsetMs() {
    final samples = <int>[
      for (final list in _clockSamples.values)
        if (list.isNotEmpty) list.last,
    ];
    if (samples.length < 2) return 0; // need ≥2 peers to judge
    samples.sort();
    return samples[samples.length ~/ 2];
  }

  /// v4.4.0 — chain-adjusted timestamp for stamping new envelopes.
  int chainNowMs() =>
      DateTime.now().millisecondsSinceEpoch + chainOffsetMs();

  void _noteClock(String peerId, int claimedTs) {
    if (claimedTs <= 0) return;
    final list =
        _clockSamples.putIfAbsent(peerId, () => <int>[]);
    list.add(claimedTs - DateTime.now().millisecondsSinceEpoch);
    while (list.length > 10) list.removeAt(0);
  }

  // v4.3.0 CONNECT BACKOFF — the old code dialed every unlinked peer on
  // EVERY 3s beacon (4s timeout each), so one unreachable peer meant a
  // permanent dial storm. A peer is now dialed at most every 12s.
  final Map<String, DateTime> _lastDial = {};
  static const _dialCooldown = Duration(seconds: 12);

  // v4.2.0 FLAREX STORAGE GRID — every device contributes its 3GB vault to
  // one huge distributed pool (3B users = 9B GB). Beacons announce each
  // device's used/quota; this map aggregates them live.
  final Map<String, ({int used, int quota})> _peerCapacity = {};

  // v4.2.0 LIVE THROUGHPUT — real bytes over the mesh sockets.
  int bytesOut = 0; // sent on our links (all envelopes)
  int bytesIn = 0; // chunk payload bytes received
  int chunkBytesIn = 0; // media chunk bytes received only
  // v4.7.0 REAL TRANSPORT SPLIT — FLAREX Direct is a local mesh with
  // internet as the fallback door; these counters PROVE where the bytes
  // actually travel (shown live in NET HUB).
  int bytesLanOut = 0; // bytes over same-subnet (WiFi/LAN) links
  int bytesWanOut = 0; // bytes over routed (internet) links
  DateTime _throughputWindowStart = DateTime.now();
  int _windowBytes = 0;
  double _lastThroughputBps = 0;

  void _noteBytesIn(int n) {
    bytesIn += n;
    chunkBytesIn += n;
    _windowBytes += n;
    final dt = DateTime.now().difference(_throughputWindowStart).inMilliseconds;
    if (dt >= 3000) {
      _lastThroughputBps = _windowBytes * 1000 / dt;
      _windowBytes = 0;
      _throughputWindowStart = DateTime.now();
    }
  }

  double get throughputBps => _lastThroughputBps;

  /// Devices in the grid (me + every beaconing peer with a capacity).
  int get gridDevices =>
      1 +
      _peerCapacity.keys
          .where((id) => peers.containsKey(id))
          .length;

  /// Total LIVE pool: my vault quota + every peer's announced quota.
  int get poolQuotaBytes {
    var total = RzChunkVault.I.quotaBytes;
    _peerCapacity.forEach((id, c) {
      if (peers.containsKey(id)) total += c.quota;
    });
    return total;
  }

  /// Total USED across the live pool.
  int get poolUsedBytes {
    var total = RzChunkVault.I.usedBytes;
    _peerCapacity.forEach((id, c) {
      if (peers.containsKey(id)) total += c.used;
    });
    return total;
  }

  final StreamController<MeshEvent> _events =
      StreamController<MeshEvent>.broadcast();
  Stream<MeshEvent> get events => _events.stream;

  // Link keys (anti-spoof handshake): peerId → key used both directions.
  final Map<String, String> _linkKeys = {};

  bool get started => _started;
  int get linkCount => _links.values.where((l) => l.up).length;

  /// NodeIds with a live TCP link right now (agent heal input).
  Set<String> get linkedIds => _links.keys.toSet();

  /// v4.2.0 — agent entry: re-dial a known peer by nodeId.
  void reconnect(String nodeId) {
    final p = peers[nodeId];
    if (p == null || _links.containsKey(nodeId)) return;
    unawaited(_connectPeer(p));
  }

  /// v4.2.0 — agent entry: flush the store-and-forward outbox immediately.
  void flushOutboxNow() => unawaited(_flushOutbox());

  /// v4.2.0 — agent entry: queue chunk fetches for a media manifest.
  void requestManifestChunks(Map manifest) {
    unawaited(fetchMissingChunks(manifest));
  }

  List<MeshPeer> get peerList => peers.values.toList()
    ..sort((a, b) => b.lastSeen.compareTo(a.lastSeen));

  // ── LIFECYCLE ──────────────────────────────────────────────────────────
  Future<void> start({
    required String nodeId,
    required String name,
    required String handle,
  }) async {
    if (_started) return;
    _myId = nodeId;
    _myName = name;
    _myHandle = handle;
    try {
      await _startUdp();
      await _startTcp();
      _beaconTimer = Timer.periodic(const Duration(seconds: 3), (_) {
        _beacon();
        _expirePeers();
      });
      _gossipTimer = Timer.periodic(const Duration(seconds: 20), (_) {
        _gossipAll();
      });
      _pingTimer = Timer.periodic(const Duration(seconds: 10), (_) {
        _probeLinks();
      });
      _outboxTimer = Timer.periodic(const Duration(seconds: 25), (_) {
        _flushOutbox();
      });
      // v4.6.0 INTERNET CYCLE — every 45s dial EVERY known peer (history
      // included) whose link is down. This is what makes FLAREX Direct run
      // THROUGH the internet connection: a peer met on any past network is
      // re-dialed across networks; reachable IPs reconnect, unreachable
      // ones fail fast and the outbox keeps holding their traffic.
      _internetTimer = Timer.periodic(const Duration(seconds: 45), (_) {
        _internetDialCycle();
      });
      _started = true;
      _restorePeerHistory();
      // v4.6.0 — refresh interface addresses BEFORE the beacon burst so the
      // very first announcements already carry every door into this device.
      unawaited(_refreshMyIps());
      // v4.2.0 CHAIN CONNECT — dial every peer we have EVER seen the moment
      // the engine starts (login). No waiting for the next beacon wave:
      // users are chained into the network within milliseconds of login.
      unawaited(_chainConnect());
      // Beacon burst — 3 rapid announcements so fresh peers find us fast.
      _beacon();
      Timer(const Duration(milliseconds: 250), _beacon);
      Timer(const Duration(milliseconds: 600), _beacon);
      unawaited(_flushOutbox());
      _events.add(MeshEvent(MeshEventType.started, {}));
      debugPrint('RzMesh started — node $_myId on :$dataPort');
    } catch (e) {
      debugPrint('RzMesh start failed: $e');
    }
  }

  Future<void> updateIdentity(String name, String handle) async {
    _myName = name;
    _myHandle = handle;
    _beacon();
  }

  Future<void> stop() async {
    _beaconTimer?.cancel();
    _gossipTimer?.cancel();
    _pingTimer?.cancel();
    _outboxTimer?.cancel();
    _internetTimer?.cancel();
    for (final l in _links.values) {
      l.kill();
    }
    _links.clear();
    _udp?.close(); // RawDatagramSocket.close() is void
    await _server?.close();
    _udp = null;
    _server = null;
    _started = false;
  }

  // ── DISCOVERY (UDP) ────────────────────────────────────────────────────
  Future<void> _startUdp() async {
    _udp = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      discoveryPort,
      reuseAddress: true,
      reusePort: false,
    );
    _udp!.broadcastEnabled = true;
    _udp!.listen((ev) {
      if (ev != RawSocketEvent.read) return;
      final dg = _udp!.receive();
      if (dg == null) return;
      try {
        final j = jsonDecode(utf8.decode(dg.data));
        if (j is! Map || j['t'] != 'beacon') return;
        final id = '${j['id'] ?? ''}';
        if (id == _myId || !RzId.valid(id)) return;
        final ip = dg.address.address;
        _upsertPeer(id, ip, (j['tcp'] ?? dataPort) as int,
            name: '${j['name'] ?? ''}', handle: '${j['handle'] ?? ''}');
        // v4.2.0 STORAGE GRID — track every device's vault contribution.
        final cap = j['cap'];
        if (cap is List && cap.length >= 2) {
          _peerCapacity[id] = (
            used: (cap[0] as num?)?.toInt() ?? 0,
            quota: (cap[1] as num?)?.toInt() ?? 0,
          );
        }
        // v4.6.0 INTERNET TRANSPORT — persist every announced interface
        // address so this peer stays dialable across networks.
        final annIps = j['ips'];
        if (annIps is List && annIps.isNotEmpty) {
          final p0b = peers[id];
          if (p0b != null) {
            p0b.ips = annIps.map((e) => '$e').where((e) => e.isNotEmpty).toList();
          }
        }
        // v4.4.0 FLAREX BOX — tower-grade relay announcement.
        final p0 = peers[id];
        if (p0 != null) p0.isBox = j['box'] == 1;
      } catch (_) {}
    });
    _beacon();
  }

  void _beacon() {
    try {
      // v4.2.0: beacons also announce ACTIVE presence ('on') and this
      // device's contribution to the FLAREX STORAGE GRID ('cap').
      // v4.6.0: 'ips' announces EVERY interface address (WiFi + mobile) —
      // peers persist them and re-dial across networks later.
      final vault = RzChunkVault.I;
      _udp?.send(
        utf8.encode(jsonEncode({
          't': 'beacon',
          'id': _myId,
          'name': _myName,
          'handle': _myHandle,
          'tcp': dataPort,
          'on': 1,
          'cap': [vault.usedBytes, vault.quotaBytes],
          'ips': _myIps(),
          if (thisDeviceIsBox) 'box': 1,
          'ts': DateTime.now().millisecondsSinceEpoch,
        })),
        InternetAddress('255.255.255.255'),
        discoveryPort,
      );
    } catch (_) {}
  }

  /// Distance-vector advertisement: tell the neighbour what we can reach
  /// and how fast, so the router can build multi-hop paths.
  Future<void> _sendRouteAdv(_Link link) async {
    final reach = <String, int>{};
    _directReach().forEach((id, rtt) {
      if (id != link.peerId) reach[id] = rtt;
    });
    RzRouter.I.linkViews().forEach((v) {
      if (v.up && v.nodeId != link.peerId) {
        reach[v.nodeId] = v.rttMs.round().clamp(1, 60000);
      }
    });
    if (reach.isEmpty) return;
    link.send({'t': 'route-adv', 'from': _myId, 'reach': reach});
  }

  /// v4.2.0 CHAIN CONNECT — dial every peer from restored history in
  /// parallel (small stagger to avoid a connect storm). This is what makes
  /// "login holei shob user ekta chain e connect hoye jay" real.
  Future<void> _chainConnect() async {
    final targets = peers.values
        .where((p) => p.ip.isNotEmpty && !_links.containsKey(p.nodeId))
        .toList();
    var stagger = 0;
    for (final p in targets) {
      Future.delayed(Duration(milliseconds: stagger), () {
        if (_started && !_links.containsKey(p.nodeId)) {
          unawaited(_connectPeer(p));
        }
      });
      stagger = (stagger + 40) % 400;
    }
  }

  // ── v4.6.0 INTERNET TRANSPORT ──────────────────────────────────────────
  // "Shob to internet connection sarai chole" — FLAREX Direct rides the
  // user's own internet connection. Three real mechanisms:
  //
  //  1. BEACONS announce EVERY interface address (WiFi + mobile), so peers
  //     learn all the doors into each other and persist them.
  //  2. The DIAL loop tries every stored address of a peer — LAN subnet or
  //     routed — so crossing networks does not orphan the chain.
  //  3. The 45s INTERNET CYCLE re-dials every known-but-unlinked peer from
  //     history; unreachable ones fail fast and the outbox keeps holding
  //     their traffic until a door opens again.

  List<String> _myIpsCache = [];
  DateTime _myIpsAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// This device's non-loopback IPv4 addresses (WiFi LAN + mobile iface).
  /// Sync read from the cache; the real interface scan runs async (its
  /// result feeds the next beacon — beacons fire every 3s, so the first
  /// refresh lands within one cycle).
  List<String> _myIps() {
    if (DateTime.now().difference(_myIpsAt).inSeconds >= 30) {
      unawaited(_refreshMyIps());
    }
    return _myIpsCache;
  }

  Future<void> _refreshMyIps() async {
    try {
      final ifaces = await NetworkInterface.list(
          includeLoopback: false, type: InternetAddressType.IPv4);
      _myIpsCache =
          ifaces.expand((i) => i.addresses.map((a) => a.address)).toList();
      _myIpsAt = DateTime.now();
    } catch (_) {}
  }

  /// True when [ip] shares a /24 subnet with one of our interfaces —
  /// i.e. the link is local; everything else is routed (internet).
  bool _isLanAddr(String ip) {
    final me = _myIps();
    if (ip.isEmpty || me.isEmpty) return false;
    final octets = ip.split('.');
    if (octets.length != 4) return false;
    for (final mine in me) {
      final m = mine.split('.');
      if (m.length == 4 &&
          m[0] == octets[0] &&
          m[1] == octets[1] &&
          m[2] == octets[2]) {
        return true;
      }
    }
    return false;
  }

  /// v4.6.0 INTERNET CYCLE — re-dial every known peer without a link,
  /// including peers that are NOT visible in the current LAN (their stored
  /// addresses are tried across the internet connection; each candidate
  /// fails in ≤4s and never blocks the rest of the mesh).
  void _internetDialCycle() {
    if (!_started) return;
    for (final p in peers.values) {
      if (p.ip.isEmpty && p.ips.isEmpty) continue;
      if (_links.containsKey(p.nodeId)) continue;
      if (!_mayDial(p.nodeId)) continue;
      unawaited(_connectPeer(p));
    }
  }

  /// How many live links are routed (internet) rather than local.
  int get internetLinkCount {
    var n = 0;
    _links.forEach((id, _) {
      final p = peers[id];
      if (p != null && p.transport == 'net') n++;
    });
    return n;
  }

  Map<String, int> _directReach() {
    final m = <String, int>{};
    peers.forEach((id, p) {
      if (p.rttMs > 0 && _links.containsKey(id)) m[id] = p.rttMs;
    });
    return m;
  }

  void _upsertPeer(String id, String ip, int tcpPort,
      {String name = '', String handle = ''}) {
    final fresh = !peers.containsKey(id);
    final p = peers.putIfAbsent(
        id,
        () => MeshPeer(
              nodeId: id,
              ip: ip,
              tcpPort: tcpPort,
              name: name,
              handle: handle,
            ));
    p.ip = ip;
    p.tcpPort = tcpPort;
    p.lastSeen = DateTime.now();
    if (name.isNotEmpty) p.name = name;
    if (handle.isNotEmpty) p.handle = handle;
    if (fresh) {
      _events.add(MeshEvent(MeshEventType.peerDiscovered, {'peer': p}));
      unawaited(RzNodeDB.I.put('${RzDbPaths.nMeshPeers}/$id', p.toJson()));
    }
    if (!_links.containsKey(id) && _mayDial(id)) {
      unawaited(_connectPeer(p));
    }
  }

  bool _mayDial(String id) {
    final last = _lastDial[id];
    return last == null ||
        DateTime.now().difference(last) >= _dialCooldown;
  }

  void _expirePeers() {
    final cutoff = DateTime.now().subtract(const Duration(seconds: 15));
    peers.removeWhere((_, p) {
      final gone = p.lastSeen.isBefore(cutoff) && !_links.containsKey(p.nodeId);
      return gone;
    });
  }

  void _restorePeerHistory() {
    final v = RzNodeDB.I.peek(RzDbPaths.nMeshPeers);
    if (v is! Map) return;
    v.forEach((id, raw) {
      if (raw is! Map || '$id' == _myId) return;
      peers['$id'] = MeshPeer.fromJson('$id', Map<String, dynamic>.from(raw));
    });
  }

  /// Manual connect (fallback for APs that block UDP broadcast).
  Future<void> addManualPeer(String ip) async {
    final p = MeshPeer(
      nodeId: 'manual_${ip.replaceAll('.', '_')}',
      ip: ip,
      tcpPort: dataPort,
      name: 'Manual peer',
      handle: '',
    );
    peers[p.nodeId] = p;
    await _connectPeer(p);
  }

  // ── LINKS (TCP) ────────────────────────────────────────────────────────
  Future<void> _startTcp() async {
    _server = await ServerSocket.bind(InternetAddress.anyIPv4, dataPort);
    _server!.listen((sock) {
      _adopt(SocketSide(sock, remote: true));
    });
  }

  Future<void> _connectPeer(MeshPeer p) async {
    if (_links.containsKey(p.nodeId)) return;
    if (!_mayDial(p.nodeId)) return; // v4.3.0 — no dial storms
    _lastDial[p.nodeId] = DateTime.now();
    // v4.6.0 INTERNET TRANSPORT — try EVERY door we know: the last-seen
    // IP first, then every other announced interface address. A peer met
    // on WiFi stays dialable when we are on mobile data (and vice versa):
    // the LAN address hits instantly, routed addresses attempt real
    // internet reachability; failures are fast and harmless.
    final candidates = <String>[
      if (p.ip.isNotEmpty) p.ip,
      ...p.ips.where((c) => c.isNotEmpty && c != p.ip),
    ];
    for (final cand in candidates) {
      try {
        final sock = await Socket.connect(cand, p.tcpPort,
            timeout: const Duration(seconds: 4));
        p.transport = _isLanAddr(sock.remoteAddress.address) ? 'lan' : 'net';
        p.ip = cand;
        _adopt(SocketSide(sock, remote: false), peerId: p.nodeId);
        unawaited(RzNodeDB.I
            .put('${RzDbPaths.nMeshPeers}/${p.nodeId}', p.toJson()));
        return;
      } catch (_) {
        // Unreachable on this door — try the next address.
      }
    }
    // Unreachable — retried by the agent's backoff / internet cycle.
  }

  /// v4.3.0 — when a NEW link to the same peer completes its handshake
  /// (both devices dialed each other), quietly retire the OLD socket so
  /// exactly one live link per peer remains. The old link's close callback
  /// is detached first so it cannot unregister the winner.
  void _retireOldLink(String id, _Link winner) {
    final old = _links[id];
    if (old == null || identical(old, winner)) return;
    old.side.onClose = null;
    old.side.close();
  }

  void _adopt(SocketSide side, {String? peerId}) {
    final link = _Link(this, side, announcedId: peerId);
    side.onLine = (Map<String, dynamic> j) => _onEnvelope(link, j);
    side.onClose = () {
      // v4.3.0 IDENTITY GUARD — when two devices dial each other at once,
      // the loser socket is closed on purpose. Its close callback must NOT
      // remove the WINNING link from _links (the old code did exactly
      // that: the live link silently vanished from routing).
      if (link.peerId != null && identical(_links[link.peerId], link)) {
        _links.remove(link.peerId);
        RzRouter.I.reportLink(link.peerId!, up: false);
        _events.add(MeshEvent(MeshEventType.peerLost, {'id': link.peerId}));
      }
    };
    side.listen();
    // Handshake — announces identity and requests the peer's manifest.
    link.send({
      't': 'hello',
      'id': _newEnvId(),
      'from': _myId,
      'profile': {'name': _myName, 'handle': _myHandle},
      'proto': protoVersion,
    });
  }

  // ── ENVELOPE ENGINE ────────────────────────────────────────────────────
  Future<void> _onEnvelope(_Link link, Map<String, dynamic> j) async {
    final t = '${j['t'] ?? ''}';
    final from = '${j['from'] ?? ''}';

    // v4.4.0 SMART AI FIREWALL — banned and quarantined nodes are dropped
    // before their packets are even parsed; flooders earn strikes here.
    if (t != 'hello' && t != 'welcome') {
      if (!RzGuard.I.allowFrom(from, signed: j['sig'] != null)) return;
    }

    // v4.4.0 CHAIN SIGNATURE — content envelopes carry one. Mismatch =
    // corrupted/tampered on the road → strike + drop. Repeat = the SAME
    // content already traveled here (routing loop) → silent drop.
    if (t != 'hello' && t != 'welcome' && t != 'ping' && t != 'ack') {
      final sig = envelopeSig(j);
      if (j['sig'] != null && '${j['sig']}' != sig) {
        badSigDrops++;
        RzGuard.I.strike(from.isEmpty ? (link.peerId ?? 'unknown') : from,
            'bad content signature');
        return;
      }
      if (!_markContentSig(sig)) return; // loop (or true duplicate)
      if (j['ts'] is num) _noteClock(from, (j['ts'] as num).toInt());
    }

    switch (t) {
      case 'hello':
        final id = from;
        if (!RzId.valid(id) || id == _myId) {
          await link.kill();
          return;
        }
        link.peerId = id;
        link.handshook = true;
        final prof = (j['profile'] as Map?) ?? {};
        final p = peers.putIfAbsent(
            id,
            () => MeshPeer(
                  nodeId: id,
                  ip: link.side.remoteIp,
                  tcpPort: dataPort,
                  name: '${prof['name'] ?? ''}',
                  handle: '${prof['handle'] ?? ''}',
                ));
        p.lastSeen = DateTime.now();
        if ('${prof['name']}' == 'Manual peer' && p.name == 'Manual peer') {
          p.name = 'FLAREX peer';
        }
        _retireOldLink(id, link);
        _links[id] = link;
        RzRouter.I.reportLink(id, up: true);
        _linkKeys[id] ??= _randKey();
        link.send({
          't': 'welcome',
          'from': _myId,
          'profile': {'name': _myName, 'handle': _myHandle},
          'lk': _linkKeys[id],
        });
        _events.add(MeshEvent(MeshEventType.peerLinked, {'peer': p}));
        unawaited(RzNodeDB.I.put('${RzDbPaths.nMeshPeers}/$id', p.toJson()));
        unawaited(_sendManifest(link));
        unawaited(_sendRouteAdv(link));
        unawaited(_sendPresence(link));
        break;

      case 'welcome':
        final prof = (j['profile'] as Map?) ?? {};
        final id = from;
        if (RzId.valid(id) && id != _myId) {
          link.peerId = id;
          link.handshook = true;
          _retireOldLink(id, link);
          _links[id] = link;
          RzRouter.I.reportLink(id, up: true);
          if (j['lk'] != null) _linkKeys[id] = '${j['lk']}';
          final p = peers.putIfAbsent(
              id,
              () => MeshPeer(
                    nodeId: id,
                    ip: link.side.remoteIp,
                    tcpPort: dataPort,
                    name: '${prof['name'] ?? ''}',
                    handle: '${prof['handle'] ?? ''}',
                  ));
          p.lastSeen = DateTime.now();
          _events.add(MeshEvent(MeshEventType.peerLinked, {'peer': p}));
          unawaited(_sendManifest(link));
          unawaited(_sendRouteAdv(link));
          unawaited(_sendPresence(link));
        }
        break;

      case 'guard-ban':
        // v4.4.0 — a verified ban spreading through the chain. Adopt it
        // so this device enforces the same truth at its own intake.
        if ('${j['id'] ?? ''}'.isNotEmpty) {
          unawaited(RzGuard.I.applyChainBan(
              '${j['id']}', '${j['reason'] ?? ''}'));
        }
        break;

      case 'presence':
        // v4.2.0 ACTIVE/INACTIVE — a peer telling us which FLAREX numbers
        // are live right now (us + its own links). Each id lands in the
        // presence tree with a fresh heartbeat so the app sees ACTIVE.
        final ids = (j['ids'] as List?) ?? const [];
        final now = DateTime.now().millisecondsSinceEpoch;
        for (final raw in ids) {
          final pid = '$raw';
          if (pid == _myId || !RzId.valid(pid)) continue;
          unawaited(
              RzNodeDB.I.put('${RzDbPaths.nPresence}/$pid', {'ts': now}));
        }
        break;

      case 'ping':
        link.send({'t': 'pong', 'ts': j['ts'], 'from': _myId});
        break;

      case 'pong':
        final sent = (j['ts'] as num?)?.toInt() ?? 0;
        final rtt = DateTime.now().millisecondsSinceEpoch - sent;
        if (link.peerId != null) {
          RzRouter.I.reportLink(link.peerId!, up: true, rttMs: rtt);
          RzRouter.I.noteLatencySample(rtt.toDouble());
          peers[link.peerId!]?.rttMs = rtt;
        }
        break;

      case 'manifest':
        await _onManifest(link, j);
        break;

      case 'want':
        await _onWant(link, j);
        break;

      case 'obj':
        _writeRemoteObject(j['path'] as String?, j['data']);
        break;

      case 'obj-del':
        // v4.3.0 — a peer deleted content (post/story/listing/room/…).
        // v4.4.0 — comments, follow edges, live/room threads too, so
        // deleted comments/unfollows vanish mesh-wide instead of
        // resurrecting on the next gossip pull.
        final dpath = j['path'] as String?;
        if (dpath != null &&
            (dpath.startsWith('posts/') ||
                dpath.startsWith('stories/') ||
                dpath.startsWith('market/') ||
                dpath.startsWith('events/') ||
                dpath.startsWith('rooms/') ||
                dpath.startsWith('comments/') ||
                dpath.startsWith('follows/') ||
                dpath.startsWith('liveComments/') ||
                dpath.startsWith('roomThreads/') ||
                dpath.startsWith('lives/'))) {
          unawaited(RzNodeDB.I.remove(dpath));
        }
        break;

      case 'chunk-req':
        final hash = '${j['hash'] ?? ''}';
        final f = _chunkFile(hash);
        if (f != null && f.existsSync()) {
          final b = await f.readAsBytes();
          link.send({
            't': 'chunk',
            'hash': hash,
            'b64': base64Encode(b),
            'from': _myId,
          });
        }
        break;

      case 'chunk':
        _onChunk(link, j);
        break;

      case 'msg':
        await _onRoutedMessage(link, j);
        break;

      case 'ack':
        final id = '${j['id'] ?? ''}';
        _outboxRemove(id);
        RzRouter.I.delivered++;
        // v4.4.0 REAL RECEIPTS — chat messages flip to 'delivered' when
        // the peer's device actually confirms, not on a fake timer.
        final mid = j['mid'];
        final chatId = j['chatId'];
        if (mid != null && chatId != null) {
          _onChatAckHook?.call('$chatId', '$mid');
        }
        break;

      case 'route-adv':
        final reach = <String, int>{};
        ((j['reach'] as Map?) ?? {}).forEach((k, v) {
          if (v is num) reach['$k'] = v.toInt();
        });
        if (link.peerId != null) RzRouter.I.advertise(link.peerId!, reach);
        break;

      case 'frame':
      case 'room-audio':
      case 'sig':
      // v4.4.0 FIX: these envelope types were silently DROPPED by the old
      // switch (no case, no default) — notifications, story-seen receipts,
      // live/room comments and CALL AUDIO/VIDEO never reached the app even
      // though senders transmitted them. All of them are routed messages
      // (dedupe + ack + relay via _onRoutedMessage).
      case 'notify':
      case 'story-seen':
      case 'live-comment':
      case 'room-comment':
      case 'live-heart':
      case 'live-ctl':
      case 'room-ctl':
      case 'typing':
      case 'call-audio':
      case 'call-frame':
        // Routed transports registered by RzSync — pass through with the
        // same dedupe/ack semantics as chat envelopes.
        await _onRoutedMessage(link, j, silent: true);
        break;
    }
  }

  // ── GOSSIP ─────────────────────────────────────────────────────────────
  Future<void> _gossipAll() async {
    for (final link in _links.values) {
      if (link.handshook) {
        await _sendManifest(link);
        await _sendRouteAdv(link);
        await _sendPresence(link);
      }
    }
  }

  /// v4.2.0 PRESENCE GOSSIP — announce me + my live links as ACTIVE.
  /// Receivers write fresh heartbeats for those FLAREX numbers, so
  /// active/inactive status propagates multi-hop across the chain.
  Future<void> _sendPresence(_Link link) async {
    final ids = <String>[_myId];
    final now = DateTime.now();
    peers.forEach((id, p) {
      if (id != _myId &&
          _links.containsKey(id) &&
          now.difference(p.lastSeen).inSeconds < 60) {
        ids.add(id);
      }
    });
    link.send({'t': 'presence', 'from': _myId, 'ids': ids});
  }

  Future<void> _sendManifest(_Link link) async {
    final posts = RzNodeDB.I.peek(RzDbPaths.nPosts);
    final have = <String, int>{};
    final stats = <String, List<int>>{};
    if (posts is Map) {
      // v4.3.0 SCALE: keep the manifest bounded — newest 300 posts only.
      final entries = posts.entries
          .where((e) => e.value is Map)
          .toList()
        ..sort((a, b) => (((b.value as Map)['createdAt'] as num?) ?? 0)
            .compareTo(((a.value as Map)['createdAt'] as num?) ?? 0));
      for (final e in entries.take(300)) {
        final v = e.value as Map;
        final created = (v['createdAt'] as num?)?.toInt() ?? 0;
        have['${e.key}'] = created;
        // Stat signature so peers whose copy drifted (new likes/comments/
        // views/shares) can re-pull the object — counts converge across
        // the mesh. v4.4.0: views + shares joined the signature.
        stats['${e.key}'] = [
          (v['likeCount'] as num?)?.toInt() ?? 0,
          (v['commentCount'] as num?)?.toInt() ?? 0,
          (v['viewCount'] as num?)?.toInt() ?? 0,
          (v['shareCount'] as num?)?.toInt() ?? 0,
        ];
      }
    }
    final users = RzNodeDB.I.peek(RzDbPaths.nUsers);
    final usersHave = <String, int>{};
    if (users is Map) {
      final ue = users.entries.where((e) => e.value is Map).toList()
        ..sort((a, b) => (((b.value as Map)['_gossipTs'] as num?) ?? 0)
            .compareTo(((a.value as Map)['_gossipTs'] as num?) ?? 0));
      for (final e in ue.take(300)) {
        usersHave['${e.key}'] =
            ((e.value as Map)['_gossipTs'] as num?)?.toInt() ?? 0;
      }
    }
    final manifests = RzNodeDB.I.peek(RzDbPaths.nVaultManifests);
    final media = <String>[];
    if (manifests is Map) {
      final me = manifests.keys.toList()..sort((a, b) => b.compareTo(a));
      for (final id in me.take(300)) {
        media.add('$id');
      }
    }
    // v4.7.0 TOMBSTONE GOSSIP — announce the newest explicit deletions so
    // every peer removes exactly what the author deleted (a missing DB row
    // alone must NEVER delete content — tombstones are the only removal).
    final tombsRaw = RzNodeDB.I.peek('postsDeleted');
    final deleted = <String, int>{};
    if (tombsRaw is Map) {
      tombsRaw.forEach((id, ts) {
        deleted['$id'] = (ts is num) ? ts.toInt() : 0;
      });
    }
    // v4.3.0 GOSSIP v3 — stories, marketplace, events, rooms and comments
    // now travel the mesh too. The old manifest carried only posts/users/
    // media, so a story (or listing or room) shared on device A was NEVER
    // visible on device B — the reported "story upload hoy dekha jay na".
    String stamp(Map? m) => m == null
        ? ''
        : ((m['ts'] as num?)?.toInt() ?? 0).toString();
    final storiesRaw = RzNodeDB.I.peek(RzDbPaths.nStories);
    final stories = <String, String>{};
    if (storiesRaw is Map) {
      storiesRaw.forEach((owner, items) {
        if (items is! Map) return;
        items.forEach((sid, s) {
          if (s is Map) stories['$owner/$sid'] = stamp(s as Map);
        });
      });
    }
    final listIds = (String root, int cap) {
      final v = RzNodeDB.I.peek(root);
      if (v is! Map) return <String>[];
      final keys = v.keys.map((e) => '$e').toList()..sort((a, b) => b.compareTo(a));
      return keys.take(cap).toList();
    };
    // v4.4.0 GOSSIP v4 — the SOCIAL GRAPH and LIVE/ROOM state now travel
    // the mesh. Before this, follows lived on one device only (follow was
    // invisible to every other device), live viewer/hearts never
    // converged, and audio-room threads stayed device-local.
    String sizeStamp(Map? m) =>
        m == null ? '' : '${m.length}'; // entry count as drift stamp
    final followsRaw = RzNodeDB.I.peek(RzDbPaths.nFollows);
    final follows = <String, String>{};
    if (followsRaw is Map) {
      followsRaw.forEach((uid, g) {
        if (g is Map) follows['$uid'] = sizeStamp(g as Map);
      });
    }
    final liveC = RzNodeDB.I.peek(RzDbPaths.nLiveComments);
    final liveComments = <String, String>{};
    if (liveC is Map) {
      liveC.forEach((lid, th) {
        if (th is Map) liveComments['$lid'] = sizeStamp(th as Map);
      });
    }
    final roomT = RzNodeDB.I.peek(RzDbPaths.nRoomThreads);
    final roomThreads = <String, String>{};
    if (roomT is Map) {
      roomT.forEach((rid, th) {
        if (th is Map) roomThreads['$rid'] = sizeStamp(th as Map);
      });
    }
    final livesRaw = RzNodeDB.I.peek(RzDbPaths.nLives);
    final lives = <String, String>{};
    if (livesRaw is Map) {
      livesRaw.forEach((lid, s) {
        if (s is! Map) return;
        final sm = s as Map;
        // Stamp = activity fingerprint so viewer/heart changes re-pull.
        final viewers = sm['viewers'] is Map ? (sm['viewers'] as Map).length : 0;
        lives['$lid'] =
            '${(sm['updatedAt'] as num?)?.toInt() ?? (sm['startedAt'] as num?)?.toInt() ?? 0}:$viewers:${(sm['hearts'] as num?)?.toInt() ?? 0}';
      });
    }
    link.send({
      't': 'manifest',
      'from': _myId,
      'posts': have,
      'stats': stats,
      'users': usersHave,
      'media': media,
      'stories': stories,
      'market': listIds(RzDbPaths.nMarket, 120),
      'events': listIds(RzDbPaths.nEvents, 120),
      'rooms': listIds(RzDbPaths.nRooms, 80),
      'follows': follows,
      'liveComments': liveComments,
      'roomThreads': roomThreads,
      'lives': lives,
      'deleted': deleted,
    });
  }

  Future<void> _onManifest(_Link link, Map<String, dynamic> j) async {
    final want = <String>[];
    final theirPosts = (j['posts'] as Map?) ?? {};
    final mine = RzNodeDB.I.peek(RzDbPaths.nPosts);
    theirPosts.forEach((id, ts) {
      final cur = mine is Map ? mine['$id'] : null;
      if (cur == null) want.add('posts/$id');
    });
    // v4.3.0 STAT CONVERGENCE — a post I hold whose like/comment counts
    // drifted from the peer's signature is re-pulled, so engagement numbers
    // travel the network instead of freezing at the values seen at first
    // discovery (the old behaviour: counts never moved on remote devices).
    final theirStats = (j['stats'] as Map?) ?? {};
    theirStats.forEach((id, sig) {
      if (sig is! List || sig.length < 2) return;
      final cur = mine is Map ? mine['$id'] : null;
      if (cur is! Map) return;
      final lk = (cur['likeCount'] as num?)?.toInt() ?? 0;
      final cm = (cur['commentCount'] as num?)?.toInt() ?? 0;
      final vw = sig.length > 2 ? (sig[2] as num).toInt() : null;
      final sh = sig.length > 3 ? (sig[3] as num).toInt() : null;
      final curVw = (cur['viewCount'] as num?)?.toInt() ?? 0;
      final curSh = (cur['shareCount'] as num?)?.toInt() ?? 0;
      if (lk != (sig[0] as num).toInt() ||
          cm != (sig[1] as num).toInt() ||
          (vw != null && vw > curVw) ||
          (sh != null && sh > curSh)) {
        final path = 'posts/$id';
        if (!want.contains(path)) want.add(path);
      }
    });
    final theirUsers = (j['users'] as Map?) ?? {};
    final myUsers = RzNodeDB.I.peek(RzDbPaths.nUsers);
    theirUsers.forEach((id, ts) {
      final cur = myUsers is Map ? myUsers['$id'] : null;
      if (cur == null && RzId.valid('$id')) want.add('users/$id');
    });
    // v4.3.0 — a post we are pulling whose comment thread we do not hold
    // yet also pulls the discussion (one want per post, capped).
    var commentWants = 0;
    final myComments = RzNodeDB.I.peek(RzDbPaths.nComments);
    for (final w in List<String>.from(want)) {
      if (!w.startsWith('posts/') || commentWants >= 25) continue;
      final pid = w.substring(6);
      if (myComments is! Map || !myComments.containsKey(pid)) {
        want.add('comments/$pid');
        commentWants++;
      }
    }
    // Media manifests — check which we don't hold, request their chunks.
    final theirMedia = (j['media'] as List?) ?? [];
    final myMedia = RzNodeDB.I.peek(RzDbPaths.nVaultManifests);
    final missingMedia = <String>[];
    for (final id in theirMedia) {
      if (myMedia is! Map || !myMedia.containsKey('$id')) {
        missingMedia.add('$id');
      }
    }
    // v4.7.0 — pull deletion tombstones we do not hold yet, then apply
    // them to the live world (explicit removals only — nothing else ever
    // deletes content on this device).
    final myTombs = RzNodeDB.I.peek('postsDeleted');
    ((j['deleted'] as Map?) ?? {}).forEach((id, ts) {
      if (myTombs is! Map || !myTombs.containsKey('$id')) {
        want.add('postsDeleted/$id');
      }
    });
    // v4.3.0 GOSSIP v3 — stories / market / events / rooms.
    final myStories = RzNodeDB.I.peek(RzDbPaths.nStories);
    ((j['stories'] as Map?) ?? {}).forEach((key, ts) {
      final parts = '$key'.split('/');
      if (parts.length != 2) return;
      final owner = parts[0];
      final sid = parts[1];
      final haveItems =
          myStories is Map ? myStories[owner] : null;
      if (haveItems is! Map || !haveItems.containsKey(sid)) {
        want.add('stories/$key');
      }
    });
    void wantMissing(String root, List? their) {
      if (their == null) return;
      final mineList = RzNodeDB.I.peek(root);
      for (final id in their) {
        if (mineList is! Map || !mineList.containsKey('$id')) {
          want.add('${root.split('/').last}/$id');
        }
      }
    }

    wantMissing(RzDbPaths.nMarket, j['market'] as List?);
    wantMissing(RzDbPaths.nEvents, j['events'] as List?);
    wantMissing(RzDbPaths.nRooms, j['rooms'] as List?);

    // v4.4.0 GOSSIP v4 — social graph + live/room state convergence.
    final myFollows = RzNodeDB.I.peek(RzDbPaths.nFollows);
    ((j['follows'] as Map?) ?? {}).forEach((uid, stamp) {
      final g = myFollows is Map ? myFollows['$uid'] : null;
      final mine = g is Map ? '${g.length}' : '';
      if (mine != '$stamp') want.add('follows/$uid');
    });
    void wantByStamp(String root, Map? their) {
      if (their == null) return;
      final mineRoot = RzNodeDB.I.peek(root);
      their.forEach((id, stamp) {
        final t = mineRoot is Map ? mineRoot['$id'] : null;
        final mine = t is Map ? '${t.length}' : '';
        if (mine != '$stamp') {
          want.add('${root.split('/').last}/$id');
        }
      });
    }

    wantByStamp(RzDbPaths.nLiveComments, j['liveComments'] as Map?);
    wantByStamp(RzDbPaths.nRoomThreads, j['roomThreads'] as Map?);
    // Live sessions: re-pull when the activity fingerprint drifted.
    final myLives = RzNodeDB.I.peek(RzDbPaths.nLives);
    ((j['lives'] as Map?) ?? {}).forEach((lid, stamp) {
      final s = myLives is Map ? myLives['$lid'] : null;
      String fp = '';
      if (s is Map) {
        final viewers = s['viewers'] is Map ? (s['viewers'] as Map).length : 0;
        fp = '${(s['updatedAt'] as num?)?.toInt() ?? (s['startedAt'] as num?)?.toInt() ?? 0}:$viewers:${(s['hearts'] as num?)?.toInt() ?? 0}';
      }
      if (fp != '$stamp') want.add('lives/$lid');
    });

    if (want.isNotEmpty) {
      link.send({'t': 'want', 'from': _myId, 'paths': want.take(220)});
    }
    if (missingMedia.isNotEmpty) {
      link.send({
        't': 'want',
        'from': _myId,
        'paths': missingMedia.take(60).map((e) => 'manifest/$e').toList(),
      });
    }
  }

  Future<void> _onWant(_Link link, Map<String, dynamic> j) async {
    final paths = (j['paths'] as List?) ?? [];
    for (final raw in paths) {
      final p = '$raw';
      if (p.startsWith('posts/')) {
        final v = RzNodeDB.I.peek(p);
        if (v != null) {
          link.send({'t': 'obj', 'from': _myId, 'path': p, 'data': v});
        }
      } else if (p.startsWith('users/')) {
        final v = RzNodeDB.I.peek(p);
        if (v is Map) {
          final pub = Map<String, dynamic>.from(v);
          pub.remove('email'); // never leak vault email over the mesh
          pub['_gossipTs'] = DateTime.now().millisecondsSinceEpoch;
          link.send({'t': 'obj', 'from': _myId, 'path': p, 'data': pub});
        }
      } else if (p.startsWith('stories/')) {
        // v4.3.0 — stories are now mesh objects (24h life, full fidelity:
        // kind/text/color/stickers/framing travel inside the node).
        final rest = p.substring('stories/'.length); // owner/sid
        final v = RzNodeDB.I.peek('${RzDbPaths.nStories}/$rest');
        if (v is Map) {
          link.send({
            't': 'obj',
            'from': _myId,
            'path': '${RzDbPaths.nStories}/$rest',
            'data': v,
          });
        }
      } else if (p.startsWith('market/')) {
        final v = RzNodeDB.I.peek('${RzDbPaths.nMarket}/${p.substring(7)}');
        if (v is Map) {
          link.send({'t': 'obj', 'from': _myId, 'path': p, 'data': v});
        }
      } else if (p.startsWith('events/')) {
        final v = RzNodeDB.I.peek('${RzDbPaths.nEvents}/${p.substring(7)}');
        if (v is Map) {
          link.send({'t': 'obj', 'from': _myId, 'path': p, 'data': v});
        }
      } else if (p.startsWith('rooms/')) {
        final v = RzNodeDB.I.peek('${RzDbPaths.nRooms}/${p.substring(6)}');
        if (v is Map) {
          link.send({'t': 'obj', 'from': _myId, 'path': p, 'data': v});
        }
      } else if (p.startsWith('comments/')) {
        // v4.3.0 — comment threads ride the mesh so a post's discussion is
        // complete on every device that holds the post.
        final v = RzNodeDB.I.peek('${RzDbPaths.nComments}/${p.substring(9)}');
        if (v is Map) {
          link.send({'t': 'obj', 'from': _myId, 'path': p, 'data': v});
        }
      } else if (p.startsWith('follows/')) {
        // v4.4.0 GOSSIP v4 — the social graph is served per user.
        final v = RzNodeDB.I.peek('${RzDbPaths.nFollows}/${p.substring(8)}');
        if (v is Map) {
          link.send({'t': 'obj', 'from': _myId, 'path': p, 'data': v});
        }
      } else if (p.startsWith('liveComments/')) {
        final v =
            RzNodeDB.I.peek('${RzDbPaths.nLiveComments}/${p.substring(13)}');
        if (v is Map) {
          link.send({'t': 'obj', 'from': _myId, 'path': p, 'data': v});
        }
      } else if (p.startsWith('roomThreads/')) {
        final v =
            RzNodeDB.I.peek('${RzDbPaths.nRoomThreads}/${p.substring(12)}');
        if (v is Map) {
          link.send({'t': 'obj', 'from': _myId, 'path': p, 'data': v});
        }
      } else if (p.startsWith('lives/')) {
        final v = RzNodeDB.I.peek('${RzDbPaths.nLives}/${p.substring(6)}');
        if (v is Map) {
          link.send({'t': 'obj', 'from': _myId, 'path': p, 'data': v});
        }
      } else if (p.startsWith('postsDeleted/')) {
        // v4.7.0 — tombstones are served like objects so deletions converge
        // even on peers that were offline when the author deleted.
        final v = RzNodeDB.I.peek(p);
        if (v != null) {
          link.send({'t': 'obj', 'from': _myId, 'path': p, 'data': v});
        }
      } else if (p.startsWith('manifest/')) {
        final id = p.substring('manifest/'.length);
        final v = RzNodeDB.I.peek('${RzDbPaths.nVaultManifests}/$id');
        if (v is Map) {
          link.send({
            't': 'obj',
            'from': _myId,
            'path': '${RzDbPaths.nVaultManifests}/$id',
            'data': v,
          });
        }
      }
    }
  }

  void _writeRemoteObject(String? path, dynamic data) {
    if (path == null || data == null) return;
    if (path.startsWith('posts/') ||
        path.startsWith('users/') ||
        path.startsWith('stories/') ||
        path.startsWith('market/') ||
        path.startsWith('events/') ||
        path.startsWith('rooms/') ||
        path.startsWith('lives/')) {
      unawaited(RzNodeDB.I.put(path, data));
    } else if (path.startsWith('comments/')) {
      // v4.3.0 — comment threads MERGE per comment (a peer's thread copy
      // must never erase locally-written comments).
      final postId = path.substring('comments/'.length);
      if (data is Map) {
        data.forEach((cid, c) {
          if (c is Map) {
            unawaited(RzNodeDB.I.put(
                '${RzDbPaths.nComments}/$postId/$cid', c));
          }
        });
      }
    } else if (path.startsWith('follows/')) {
      // v4.4.0 — the social graph MERGES per edge (a peer's graph copy must
      // never erase local follow edges).
      final uid = path.substring('follows/'.length);
      if (data is Map) {
        data.forEach((kind, edges) {
          if (edges is Map) {
            edges.forEach((target, flag) {
              unawaited(RzNodeDB.I.put(
                  '${RzDbPaths.nFollows}/$uid/$kind/$target', flag));
            });
          }
        });
      }
    } else if (path.startsWith('liveComments/')) {
      final liveId = path.substring('liveComments/'.length);
      if (data is Map) {
        data.forEach((cid, c) {
          if (c is Map) {
            unawaited(RzNodeDB.I.put(
                '${RzDbPaths.nLiveComments}/$liveId/$cid', c));
          }
        });
      }
    } else if (path.startsWith('roomThreads/')) {
      final roomId = path.substring('roomThreads/'.length);
      if (data is Map) {
        data.forEach((tid, t) {
          if (t is Map) {
            unawaited(RzNodeDB.I.put(
                '${RzDbPaths.nRoomThreads}/$roomId/$tid', t));
          }
        });
      }
    } else if (path.startsWith('postsDeleted/')) {
      // v4.7.0 — deletion tombstones travel as objects so EVERY device
      // removes exactly what the author deleted (and nothing else).
      unawaited(RzNodeDB.I.put(path, data));
    } else if (path.startsWith(RzReferral.claimsRoot)) {
      // v4.7.2 — Jio-style referral claims travel as objects. Only the
      // device whose FLAREX Number matches the claim's `to` validates the
      // chain hash and grants +1GB; every other device ignores it and
      // NOTHING is written (claims are processed, never stored).
      unawaited(RzReferral.I
          .processClaim(path, Map<String, dynamic>.from(data as Map)));
    } else if (path.startsWith('${RzDbPaths.nVaultManifests}/')) {
      // Remote media manifest — queue chunk fetches from this peer.
      unawaited(RzNodeDB.I.put(path, data));
      unawaited(fetchMissingChunks(data));
    }
  }

  // ── CHUNK SYNC ─────────────────────────────────────────────────────────
  Future<void> fetchMissingChunks(Map manifest) async {
    final chunks = (manifest['chunks'] as List? ?? []).map((e) => '$e');
    for (final hash in chunks) {
      if (!_vaultHasChunk(hash)) {
        // v4.7.0 PERSISTENT WANT — the want-set is re-drained every 15s
        // until the chunk actually lands. The old fire-once request died
        // with any link flap: the chunk was NEVER re-requested and the
        // reel stayed "chunks are not on this device yet" forever.
        _wantChunks[hash] ??= DateTime.now();
        if (!_pendingChunkRequests.contains(hash)) {
          _pendingChunkRequests.add(hash);
        }
      }
    }
    await _drainChunkRequests();
  }

  final List<String> _pendingChunkRequests = [];
  // v4.7.0 — hashes we still want (retried until satisfied or 2h old).
  final Map<String, DateTime> _wantChunks = {};
  Timer? _chunkRetryTimer;

  void _ensureChunkRetryTimer() {
    _chunkRetryTimer ??= Timer.periodic(const Duration(seconds: 15), (_) {
      _requeueUnsatisfiedChunks();
    });
  }

  void _requeueUnsatisfiedChunks() {
    if (_wantChunks.isEmpty) return;
    final now = DateTime.now();
    final cutoff = now.subtract(const Duration(hours: 2));
    _wantChunks.removeWhere((hash, since) {
      if (since.isBefore(cutoff)) return true; // give up after 2h
      return _vaultHasChunk(hash); // satisfied — stop wanting
    });
    if (_wantChunks.isEmpty) return;
    if (_pendingChunkRequests.isNotEmpty) return; // a drain is in flight
    for (final hash in _wantChunks.keys) {
      _pendingChunkRequests.add(hash);
    }
    unawaited(_drainChunkRequests());
  }

  Future<void> _drainChunkRequests() async {
    if (_pendingChunkRequests.isEmpty) return;
    _ensureChunkRetryTimer();
    // v4.7.0 LAN-FIRST TRANSPORT — FLAREX Direct is a LOCAL mesh first:
    // heavy media rides same-subnet links whenever one exists, and the
    // routed (internet) links only carry the overflow. Order = LAN links
    // first, then internet links (v4.2/v4.6 spread blindly).
    int rank(_Link l) {
      final p = l.peerId != null ? peers[l.peerId] : null;
      final ip = p?.ip ?? '';
      return _isLanAddr(ip) ? 0 : 1;
    }

    final links = _links.values
        .where((l) => l.handshook && l.up)
        .toList()
      ..sort((a, b) => rank(a).compareTo(rank(b)));
    final fan = links.take(6).toList(growable: false);
    if (fan.isEmpty) return; // want-set holds; the retry timer re-drains
    final reqs = List<String>.from(_pendingChunkRequests);
    _pendingChunkRequests.clear();
    for (var i = 0; i < reqs.length; i++) {
      fan[i % fan.length]
          .send({'t': 'chunk-req', 'from': _myId, 'hash': reqs[i]});
    }
  }

  void _onChunk(_Link link, Map<String, dynamic> j) {
    try {
      final hash = '${j['hash'] ?? ''}';
      final bytes = base64Decode('${j['b64'] ?? ''}');
      _noteBytesIn(bytes.lengthInBytes);
      _storeChunkLocal(hash, bytes);
      _wantChunks.remove(hash); // v4.7.0 — satisfied, stop wanting
      RzRouter.I.delivered++;
      _events.add(MeshEvent(MeshEventType.chunkArrived,
          {'hash': hash, 'bytes': bytes.lengthInBytes}));
    } catch (_) {}
  }

  static Future<bool> Function(String hash, Uint8List bytes)?
      _storeChunkHook;
  static bool Function(String hash)? _hasChunkHook;
  static File? Function(String hash)? _chunkFileHook;

  static void wireChunkStore({
    required Future<bool> Function(String, Uint8List) store,
    required bool Function(String) has,
    required File? Function(String) file,
  }) {
    _storeChunkHook = store;
    _hasChunkHook = has;
    _chunkFileHook = file;
  }

  bool _vaultHasChunk(String hash) => _hasChunkHook?.call(hash) ?? false;

  Future<void> _storeChunkLocal(String hash, Uint8List bytes) async {
    await _storeChunkHook?.call(hash, bytes);
  }

  File? _chunkFile(String hash) => _chunkFileHook?.call(hash);

  // ── ROUTED TRANSPORT (chat / calls / frames) ───────────────────────────
  /// Send an envelope to a FLAREX address through the mesh.
  /// Returns true when it left the device (ack is separate).
  Future<bool> sendTo(String destNodeId, Map<String, dynamic> envelope,
      {bool heavyPayload = false}) async {
    if (destNodeId.isEmpty || destNodeId == _myId) return false;
    final decision =
        RzRouter.I.decide(destNodeId, heavyPayload: heavyPayload);
    switch (decision.kind) {
      case RouteKind.direct:
      case RouteKind.relay:
        final link = _links[decision.nextHop];
        if (link != null && link.up) {
          final env = {
            ...envelope,
            'id': envelope['id'] ?? _newEnvId(),
            'to': destNodeId,
            'from': envelope['from'] ?? _myId,
            'ts': envelope['ts'] ?? chainNowMs(),
            'ttl': 4,
            'via': [if (decision.kind == RouteKind.relay) decision.nextHop],
          };
          env['sig'] = envelopeSig(env);
          _markContentSig('${env['sig']}');
          final ok = link.send(env);
          if (ok) {
            _markSeen('${env['id']}');
            return true;
          }
        }
        return _queueEnvelope(destNodeId, envelope);
      case RouteKind.queue:
        return _queueEnvelope(destNodeId, envelope);
    }
  }

  Future<bool> _queueEnvelope(String dest, Map<String, dynamic> envelope) async {
    final id = '${envelope['id'] ?? _newEnvId()}';
    await RzNodeDB.I.put('${RzDbPaths.nMeshOutbox}/$dest/$id', {
      ...envelope,
      'id': id,
      'to': dest,
      'queuedAt': DateTime.now().millisecondsSinceEpoch,
    });
    RzRouter.I.bumpOutbox(dest, 1);
    _events.add(MeshEvent(MeshEventType.envelopeQueued, {'id': id, 'to': dest}));
    return false;
  }

  Future<void> _flushOutbox() async {
    final box = RzNodeDB.I.peek(RzDbPaths.nMeshOutbox);
    if (box is! Map || box.isEmpty) return;
    for (final dest in box.keys.toList()) {
      final decision = RzRouter.I.decide('$dest');
      if (decision.kind == RouteKind.queue) continue;
      final items = box['$dest'];
      if (items is! Map) continue;
      final link = _links[decision.nextHop];
      if (link == null || !link.up) continue;
      for (final id in items.keys.toList()) {
        final env = items['$id'];
        if (env is Map) {
          final out = Map<String, dynamic>.from(env);
          out['ttl'] = 4;
          out['from'] = out['from'] ?? _myId;
          out['ts'] = out['ts'] ?? chainNowMs();
          out['sig'] = envelopeSig(out);
          link.send(out);
        }
      }
    }
  }

  Future<void> _outboxRemove(String envId) async {
    final box = RzNodeDB.I.peek(RzDbPaths.nMeshOutbox);
    if (box is! Map) return;
    for (final dest in box.keys) {
      final items = box['$dest'];
      if (items is Map && items.containsKey(envId)) {
        await RzNodeDB.I.remove('${RzDbPaths.nMeshOutbox}/$dest/$envId');
        RzRouter.I.bumpOutbox('$dest', -1);
      }
    }
  }

  Future<void> _onRoutedMessage(_Link link, Map<String, dynamic> j,
      {bool silent = false}) async {
    final id = '${j['id'] ?? ''}';
    final to = '${j['to'] ?? ''}';
    final from = '${j['from'] ?? ''}';
    if (id.isEmpty || _isSeen(id)) return;
    _markSeen(id);

    if (to == _myId || to.isEmpty) {
      // Deliver to the app.
      // v4.4.0: the ack echoes mid/chatId so the sender's ticks move from
      // REAL confirmations (the old 300ms fake timer is deleted).
      link.send({
        't': 'ack',
        'id': id,
        'from': _myId,
        if (j['mid'] != null) 'mid': j['mid'],
        if (j['chatId'] != null) 'chatId': j['chatId'],
      });
      _events.add(MeshEvent(MeshEventType.envelopeArrived, {
        'type': j['t'],
        'from': from,
        'payload': j,
      }));
      final handler = _deliverHook;
      if (handler != null) {
        await handler(Map<String, dynamic>.from(j));
      }
      return;
    }
    // Relay onward — unless the agent has paused relaying for this device
    // (low battery / overheating). Own traffic is never delayed; OTHER
    // people's packets wait for a stronger route. That is the delay policy.
    if (relayPaused) return;
    var ttl = (j['ttl'] as num?)?.toInt() ?? 4;
    ttl -= 1;
    if (ttl <= 0) return;
    final decision = RzRouter.I.decide(to, heavyPayload: j['t'] == 'chunk');
    if (decision.kind == RouteKind.queue) {
      await _queueEnvelope(to, j);
      return;
    }
    final next = _links[decision.nextHop];
    next?.send({...j, 'ttl': ttl});
  }

  static Future<void> Function(Map<String, dynamic> envelope)? _deliverHook;

  static void wireDelivery(Future<void> Function(Map<String, dynamic>) hook) {
    _deliverHook = hook;
  }

  /// v4.4.0 — set by RzSync: marks a chat message 'delivered' when the
  /// receiving device acks it.
  static void Function(String chatId, String mid)? _onChatAckHook;
  static void wireChatAck(void Function(String chatId, String mid) hook) {
    _onChatAckHook = hook;
  }

  // ── LINK PROBES ────────────────────────────────────────────────────────
  void _probeLinks() {
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final l in _links.values) {
      if (l.handshook) l.send({'t': 'ping', 'ts': now, 'from': _myId});
    }
  }

  /// One-hop broadcast to every linked peer (live frames, room audio).
  void broadcastEnvelope(Map<String, dynamic> env) {
    final id = '${env['id'] ?? _newEnvId()}';
    _markSeen(id);
    final out = {
      ...env,
      'id': id,
      'from': env['from'] ?? _myId,
      if (env['ts'] == null) 'ts': chainNowMs(),
    };
    // v4.4.0 — every broadcast carries the chain signature; we also mark
    // our own content sig so a relayed copy returning to us dies instantly.
    out['sig'] = envelopeSig(out);
    _markContentSig('${out['sig']}');
    for (final l in _links.values) {
      if (l.handshook && l.up) {
        l.send(out);
      }
    }
  }

  // ── helpers ────────────────────────────────────────────────────────────
  String _newEnvId() =>
      '${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}'
      '${_rng.nextInt(0xFFFFFF).toRadixString(36).padLeft(4, '0')}';

  String _randKey() =>
      List.generate(16, (_) => _rng.nextInt(256))
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();

  bool _isSeen(String id) => _seenEnvelopes.contains(id);

  void _markSeen(String id) {
    _seenEnvelopes.add(id);
    _seenOrder.add(id);
    while (_seenOrder.length > 800) {
      _seenEnvelopes.remove(_seenOrder.removeAt(0));
    }
  }

  /// v4.4.0 — content-signature loop guard. Returns FALSE when this exact
  /// content already passed through (drop it). Bounded ring buffer.
  bool _markContentSig(String sig) {
    if (_seenSigs.contains(sig)) {
      loopDrops++;
      return false;
    }
    _seenSigs.add(sig);
    _sigOrder.add(sig);
    while (_sigOrder.length > 2048) {
      _seenSigs.remove(_sigOrder.removeAt(0));
    }
    return true;
  }
}

// ─────────────────────────────────────────────────────────────────────────
/// A discovered (or manually added) FLAREX node.
class MeshPeer {
  final String nodeId;
  String ip;
  int tcpPort;
  String name;
  String handle;
  DateTime lastSeen;
  int rttMs;
  bool isBox; // v4.4.0 — FLAREX Box (tower-grade relay)
  // v4.6.0 INTERNET TRANSPORT — every interface address the peer's beacons
  // announced (LAN + mobile). The dial loop tries them ALL, so a peer seen
  // once on any network stays reachable when we cross networks again.
  List<String> ips;
  // v4.6.0 — how the live link reaches this peer: 'lan' (same subnet as one
  // of our interfaces) or 'net' (routed — through the internet connection).
  String transport;
  MeshPeer({
    required this.nodeId,
    required this.ip,
    required this.tcpPort,
    required this.name,
    required this.handle,
    DateTime? lastSeen,
    this.rttMs = 0,
    this.isBox = false,
    List<String>? ips,
    this.transport = '',
  })  : ips = ips ?? [],
        lastSeen = lastSeen ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'ip': ip,
        'tcp': tcpPort,
        'name': name,
        'handle': handle,
        'lastSeen': lastSeen.millisecondsSinceEpoch,
        'rtt': rttMs,
        'box': isBox,
        'ips': ips,
        'transport': transport,
      };

  factory MeshPeer.fromJson(String id, Map<String, dynamic> j) => MeshPeer(
        nodeId: id,
        ip: '${j['ip'] ?? ''}',
        tcpPort: (j['tcp'] as num?)?.toInt() ?? RzMesh.dataPort,
        name: '${j['name'] ?? ''}',
        handle: '${j['handle'] ?? ''}',
        lastSeen: DateTime.fromMillisecondsSinceEpoch(
            (j['lastSeen'] as num?)?.toInt() ?? 0),
        rttMs: (j['rtt'] as num?)?.toInt() ?? 0,
        isBox: j['box'] == 1,
        ips: (j['ips'] as List?)?.map((e) => '$e').toList() ?? [],
        transport: '${j['transport'] ?? ''}',
      );

  bool get linked => RzMesh.I._links.containsKey(nodeId);
}

class MeshEvent {
  final MeshEventType type;
  final Map<String, dynamic> data;
  MeshEvent(this.type, this.data);
  DateTime get at => DateTime.now();
}

enum MeshEventType {
  started,
  peerDiscovered,
  peerLinked,
  peerLost,
  envelopeArrived,
  envelopeQueued,
  chunkArrived,
}

/// One live TCP session.
class _Link {
  final RzMesh _mesh;
  final SocketSide side;
  String? peerId;
  bool handshook = false;
  bool get up => !side.closed;
  _Link(this._mesh, this.side, {this.announcedId});

  final String? announcedId;

  bool send(Map<String, dynamic> env) {
    final ok = side.send(env);
    if (ok && peerId != null) {
      // v4.7.0 — classify every outbound byte by REAL transport.
      final p = _mesh.peers[peerId];
      final lan = p != null && _mesh._isLanAddr(p.ip);
      if (lan) {
        _mesh.bytesLanOut += env.toString().length;
      } else {
        _mesh.bytesWanOut += env.toString().length;
      }
    }
    return ok;
  }

  Future<void> kill() async {
    await side.close();
    if (peerId != null) {
      _mesh._links.remove(peerId);
      RzRouter.I.reportLink(peerId!, up: false);
    }
  }
}

class SocketSide {
  final Socket sock;
  final bool remote;
  final StringBuffer _buf = StringBuffer();
  bool closed = false;
  void Function(Map<String, dynamic>)? onLine;
  void Function()? onClose;

  SocketSide(this.sock, {required this.remote})
      : remoteIp = sock.remoteAddress.address {
    // v4.2.0 SPEED: no Nagle — small envelopes (chat, presence, pings)
    // leave the device immediately instead of waiting to coalesce.
    try {
      sock.setOption(SocketOption.tcpNoDelay, true);
    } catch (_) {}
  }

  final String remoteIp;

  void listen() {
    sock
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
      (line) {
        if (line.trim().isEmpty) return;
        try {
          final j = jsonDecode(line);
          if (j is Map) {
            final typed = Map<String, dynamic>.from(j);
            onLine?.call(typed);
          }
        } catch (_) {}
      },
      onDone: () {
        closed = true;
        onClose?.call();
      },
      onError: (_) {
        closed = true;
        onClose?.call();
      },
      cancelOnError: true,
    );
  }

  bool send(Map<String, dynamic> env) {
    if (closed) return false;
    try {
      final line = jsonEncode(env);
      sock.writeln(line);
      RzMesh.I.bytesOut += line.length;
      return true;
    } catch (_) {
      closed = true;
      return false;
    }
  }

  Future<void> close() async {
    closed = true;
    try {
      await sock.close();
    } catch (_) {}
  }
}

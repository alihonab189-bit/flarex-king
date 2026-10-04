import 'dart:async';
import 'dart:collection';

/// FLAREX NET — Smart AI Router.
///
/// Every chat message, call request and media envelope travels through this
/// engine. It maintains a live picture of the mesh (direct links with RTT
/// measurements + neighbour-of-neighbour advertisements learned from gossip)
/// and picks the best path for every destination:
///
///   DIRECT  — the peer is a direct TCP neighbour (lowest latency)
///   RELAY   — a mutual neighbour forwards the envelope (multi-hop mesh)
///   QUEUE   — no route right now → store-and-forward, retried when the
///             peer (or any peer that knows the peer) reappears
///
/// Link quality = EWMA of measured RTT + a reliability penalty for recent
/// failures; path selection is Dijkstra over that cost graph. All numbers
/// shown in the Router screen are real measurements.
class RzRouter {
  RzRouter._();
  static final RzRouter I = RzRouter._();

  // ── Graph ──────────────────────────────────────────────────────────────
  /// nodeId → neighbour → cost (lower = better). Direct links are injected
  /// by the mesh; learned 2-hop edges arrive via route advertisements.
  final Map<String, Map<String, double>> _graph = {};
  final Map<String, _Link> _direct = {};

  static const _myCost = 0.0;

  // ── Stats (real, rendered in the UI) ───────────────────────────────────
  int routedDirect = 0;
  int routedRelay = 0;
  int queued = 0;
  int delivered = 0;
  double get avgLatencyMs => _latencySamples.isEmpty
      ? 0
      : _latencySamples.reduce((a, b) => a + b) / _latencySamples.length;
  final List<double> _latencySamples = [];
  final Queue<RouteDecision> decisions = Queue();
  int get queueDepth => _outboxCounts.values.fold(0, (a, b) => a + b);
  final Map<String, int> _outboxCounts = {};

  void bumpOutbox(String dest, int delta) {
    _outboxCounts[dest] = (_outboxCounts[dest] ?? 0) + delta;
    if ((_outboxCounts[dest] ?? 0) <= 0) _outboxCounts.remove(dest);
  }

  // ── Link management (called by RzMesh) ─────────────────────────────────
  void reportLink(String nodeId, {required bool up, int? rttMs}) {
    final link = _direct.putIfAbsent(nodeId, _Link.new);
    link.up = up;
    if (rttMs != null) link.observe(rttMs.toDouble());
    if (up) {
      _graph[nodeId] ??= {};
    } else {
      // Keep the graph knowledge but mark the link cost high (broken).
      link.penalty = 5000;
    }
  }

  /// Route advertisement from a neighbour: it can reach [reached] at [rtt].
  void advertise(String neighbour, Map<String, int> reached) {
    final edges = _graph.putIfAbsent(neighbour, () => {});
    reached.forEach((dest, rtt) {
      if (dest == neighbour) return;
      edges[dest] = rtt.toDouble() + 8; // +hop penalty
    });
  }

  void noteLatencySample(double ms) {
    _latencySamples.add(ms);
    if (_latencySamples.length > 120) _latencySamples.removeAt(0);
  }

  // ── DECISIONS ──────────────────────────────────────────────────────────
  /// Full routing decision for a destination node address.
  RouteDecision decide(String destNodeId, {bool heavyPayload = false}) {
    final d = _decide(destNodeId, heavyPayload: heavyPayload);
    decisions.addFirst(d);
    while (decisions.length > 60) {
      decisions.removeLast();
    }
    return d;
  }

  RouteDecision _decide(String dest, {bool heavyPayload = false}) {
    final link = _direct[dest];
    if (link != null && link.up && link.penalty < 5000) {
      routedDirect++;
      final d = RouteDecision(
        kind: RouteKind.direct,
        nextHop: dest,
        path: [dest],
        costMs: link.ewma,
        reason: 'direct link · ${link.ewma.round()}ms',
      );
      return d;
    }
    final path = _dijkstra(dest);
    if (path != null && path.length > 1) {
      // Heavy payloads (chunks, video frames) refuse slow relays.
      final first = _direct[path[1]];
      if (heavyPayload && first != null && first.ewma > 220) {
        queued++;
        return RouteDecision(
          kind: RouteKind.queue,
          nextHop: null,
          path: const [],
          costMs: 0,
          reason: 'relay too slow for media (${first.ewma.round()}ms)',
        );
      }
      routedRelay++;
      final d = RouteDecision(
        kind: RouteKind.relay,
        nextHop: path[1],
        path: path.sublist(1),
        costMs: _pathCost(path),
        reason: '${path.length - 1}-hop relay via ${_nameOf(path[1])}',
      );
      return d;
    }
    queued++;
    return RouteDecision(
      kind: RouteKind.queue,
      nextHop: null,
      path: const [],
      costMs: 0,
      reason: 'peer not in mesh — queued for next sighting',
    );
  }

  String _nameOf(String id) =>
      id.length >= 6 ? '…${id.substring(id.length - 4)}' : id;

  /// Dijkstra over the learned graph; returns [me, hop1, hop2, …, dest].
  List<String>? _dijkstra(String dest) {
    if (!_graph.containsKey(dest)) return null;
    final distMap = <String, double>{'__me__': 0};
    final prev = <String, String>{};
    final visited = <String>{};
    final nodes = <String>{'__me__', dest, ..._graph.keys};
    for (final n in _graph.entries) {
      for (final e in n.value.keys) {
        nodes.add(e);
      }
    }
    while (true) {
      String? best;
      double bestCost = double.infinity;
      for (final n in nodes) {
        if (visited.contains(n)) continue;
        final c = distMap[n] ?? double.infinity;
        if (c < bestCost) {
          bestCost = c;
          best = n;
        }
      }
      if (best == null) break;
      final current = best; // promote for the closure below
      if (current == dest) break;
      visited.add(current);
      final edges =
          current == '__me__' ? _myEdges() : (_graph[current] ?? {});
      edges.forEach((nb, cost) {
        final link = _direct[current == '__me__' ? nb : current];
        var c = cost;
        if (link != null && (!link.up || link.penalty >= 5000)) {
          c += 5000; // broken direct link — strongly discourage
        }
        final nd = bestCost + c;
        if (nd < (distMap[nb] ?? double.infinity)) {
          distMap[nb] = nd;
          prev[nb] = current;
        }
      });
    }
    if (!distMap.containsKey(dest) || (distMap[dest] ?? 1e9) > 4000) {
      return null;
    }
    final path = <String>[dest];
    var cur = dest;
    while (prev[cur] != null) {
      final p = prev[cur]!;
      if (p == '__me__') break;
      path.insert(0, p);
      cur = p;
    }
    path.insert(0, '__me__');
    return path;
  }

  Map<String, double> _myEdges() {
    final m = <String, double>{};
    _direct.forEach((id, link) {
      if (link.up && link.penalty < 5000) m[id] = link.ewma;
    });
    return m;
  }

  double _pathCost(List<String> path) {
    var total = 0.0;
    for (var i = 1; i < path.length; i++) {
      final link = _direct[path[i]];
      total += link?.ewma ?? 60;
    }
    return total;
  }

  // ── Snapshot for the UI ────────────────────────────────────────────────
  List<RouterLinkView> linkViews() => _direct.entries
      .map((e) => RouterLinkView(
            nodeId: e.key,
            up: e.value.up,
            rttMs: e.value.ewma,
            quality: e.value.quality,
          ))
      .toList();

  int get knownNodeCount => _graph.keys.length;
}

class _Link {
  bool up = false;
  double ewma = 60;
  int penalty = 0;
  final List<double> _samples = [];

  void observe(double rttMs) {
    _samples.add(rttMs);
    if (_samples.length > 8) _samples.removeAt(0);
    ewma = _samples.reduce((a, b) => a + b) / _samples.length;
    penalty = 0;
  }

  double get quality {
    if (!up || penalty >= 5000) return 0;
    if (ewma < 15) return 100;
    if (ewma > 300) return 10;
    return (100 - (ewma - 15) / 285 * 90).clamp(0, 100);
  }
}

enum RouteKind { direct, relay, queue }

class RouteDecision {
  final RouteKind kind;
  final String? nextHop;
  final List<String> path;
  final double costMs;
  final String reason;
  final DateTime at = DateTime.now();
  RouteDecision({
    required this.kind,
    required this.nextHop,
    required this.path,
    required this.costMs,
    required this.reason,
  });
  String get kindLabel => switch (kind) {
        RouteKind.direct => 'DIRECT',
        RouteKind.relay => 'RELAY',
        RouteKind.queue => 'QUEUE',
      };
}

class RouterLinkView {
  final String nodeId;
  final bool up;
  final double rttMs;
  final double quality;
  const RouterLinkView({
    required this.nodeId,
    required this.up,
    required this.rttMs,
    required this.quality,
  });
}

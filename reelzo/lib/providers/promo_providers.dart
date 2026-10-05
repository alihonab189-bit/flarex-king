import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/services/rz_node_db.dart';
import '../data/services/rz_paths.dart';
import '../data/services/rz_sync.dart';

/// REAL coin-funded promotions — persisted under 'rz_promos_v1' (JSON list).
/// A promotion is started with a real coinsProvider.spend() (the UI refuses
/// to start it when the balance is short); views then accrue
/// deterministically over the first 24h at reach = budgetCoins × 40.
final promosProvider =
    NotifierProvider<PromoNotifier, List<RzPromo>>(PromoNotifier.new);

class RzPromo {
  final String id;
  final String targetId; // post or reel id
  final String kind; // 'post' | 'reel'
  final String image; // thumbnail for the row
  final int budgetCoins;
  final int startedAtMs;
  final String status; // 'Running' | 'Ended'
  final int endedAtMs; // 0 while running
  final String goal;
  final String audience;

  const RzPromo({
    required this.id,
    required this.targetId,
    required this.kind,
    required this.image,
    required this.budgetCoins,
    required this.startedAtMs,
    this.status = 'Running',
    this.endedAtMs = 0,
    this.goal = 'More profile visits',
    this.audience = 'Automatic',
  });

  /// v4.4.0 HONESTY: this is an ESTIMATE of the audience the promotion
  /// targets (budget × 40 accounts), not a measured view count. The UI
  /// labels it 'est. reach' everywhere — FLAREX does not invent numbers.
  int get reach => budgetCoins * 40;

  /// Elapsed fraction of the 24h delivery window (0..1).
  double fractionAt(int nowMs) {
    final end = endedAtMs > 0 ? endedAtMs : nowMs;
    final secs = ((end - startedAtMs) / 1000).clamp(0, 86400).toDouble();
    return secs / 86400;
  }

  /// Views accrued so far — deterministic, never random.
  int viewsAt(int nowMs) => (reach * fractionAt(nowMs)).round();

  RzPromo copyWith({String? status, int? endedAtMs}) => RzPromo(
        id: id,
        targetId: targetId,
        kind: kind,
        image: image,
        budgetCoins: budgetCoins,
        startedAtMs: startedAtMs,
        status: status ?? this.status,
        endedAtMs: endedAtMs ?? this.endedAtMs,
        goal: goal,
        audience: audience,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'targetId': targetId,
        'kind': kind,
        'image': image,
        'budgetCoins': budgetCoins,
        'startedAtMs': startedAtMs,
        'status': status,
        'endedAtMs': endedAtMs,
        'goal': goal,
        'audience': audience,
      };

  static RzPromo fromJson(Map<String, dynamic> j) => RzPromo(
        id: j['id'] as String? ?? '',
        targetId: j['targetId'] as String? ?? '',
        kind: j['kind'] as String? ?? 'post',
        image: j['image'] as String? ?? '',
        budgetCoins: (j['budgetCoins'] as num?)?.toInt() ?? 0,
        startedAtMs: (j['startedAtMs'] as num?)?.toInt() ?? 0,
        status: j['status'] as String? ?? 'Running',
        endedAtMs: (j['endedAtMs'] as num?)?.toInt() ?? 0,
        goal: j['goal'] as String? ?? 'More profile visits',
        audience: j['audience'] as String? ?? 'Automatic',
      );
}

class PromoNotifier extends Notifier<List<RzPromo>> {
  static const _key = 'rz_promos_v1';

  @override
  List<RzPromo> build() {
    _restore();
    return const [];
  }

  Future<void> _restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_key);
      if (raw == null) return;
      final j = jsonDecode(raw) as List<dynamic>;
      state = [
        for (final e in j) RzPromo.fromJson(e as Map<String, dynamic>)
      ];
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(
          _key, jsonEncode(state.map((e) => e.toJson()).toList()));
    } catch (_) {}
  }

  /// Start a promotion (coins are spent by the UI BEFORE this call).
  void start({
    required String targetId,
    required String kind,
    required String image,
    required int budgetCoins,
    required String goal,
    required String audience,
  }) {
    state = [
      RzPromo(
        id: 'pr_${DateTime.now().millisecondsSinceEpoch}',
        targetId: targetId,
        kind: kind,
        image: image,
        budgetCoins: budgetCoins,
        startedAtMs: DateTime.now().millisecondsSinceEpoch,
        goal: goal,
        audience: audience,
      ),
      ...state,
    ];
    _save();
    // v4.4.0: a boost is REAL distribution — the promoted post is
    // re-broadcast across the mesh (its node re-pushes to every peer),
    // so it re-surfaces in feeds instead of the old behaviour of
    // spending coins with zero actual delivery.
    _rebroadcast(targetId);
  }

  void _rebroadcast(String postId) {
    // Import cycle-safe: use the node DB + mesh through RzSync directly.
    // (promo_providers already runs inside the app graph.)
    Future<void>.microtask(() async {
      final node = RzNodeDB.I.peek('${RzDbPaths.nPosts}/$postId');
      if (node is Map) {
        RzSync.I.broadcastPost(postId);
      }
    });
  }

  /// Stop a running promotion — status 'Ended', numbers frozen at now.
  bool end(String id) {
    final i = state.indexWhere((p) => p.id == id && p.status == 'Running');
    if (i < 0) return false;
    state = [...state]..[i] = state[i].copyWith(
        status: 'Ended',
        endedAtMs: DateTime.now().millisecondsSinceEpoch);
    _save();
    return true;
  }
}

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// User-uploaded music library — audio files imported from the device
/// (file picker), persisted so they survive restarts and can be attached
/// to posts, reels and stories.
class UploadedTrack {
  final String id;
  final String title;
  final String artist;
  final String path; // absolute file path of the audio file
  final int addedAtMs;

  const UploadedTrack({
    required this.id,
    required this.title,
    required this.artist,
    required this.path,
    required this.addedAtMs,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'artist': artist,
        'path': path,
        'addedAtMs': addedAtMs,
      };

  static UploadedTrack fromMap(Map<String, dynamic> j) => UploadedTrack(
        id: j['id'] as String,
        title: j['title'] as String? ?? 'Untitled',
        artist: j['artist'] as String? ?? 'You',
        path: j['path'] as String? ?? '',
        addedAtMs: j['addedAtMs'] as int? ?? 0,
      );
}

final uploadedTracksProvider =
    NotifierProvider<UploadedTracksNotifier, List<UploadedTrack>>(
        UploadedTracksNotifier.new);

class UploadedTracksNotifier extends Notifier<List<UploadedTrack>> {
  static const _key = 'rz_music_library';

  @override
  List<UploadedTrack> build() {
    _restore();
    return const [];
  }

  Future<void> _restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_key);
      if (raw == null) return;
      final list = (jsonDecode(raw) as List)
          .map((e) => UploadedTrack.fromMap(e as Map<String, dynamic>))
          .toList();
      // Assign after restore completes to avoid modifying build state.
      Future.microtask(() => state = list);
    } catch (_) {}
  }

  Future<void> add(UploadedTrack track) async {
    state = [track, ...state];
    await _persist();
  }

  Future<void> remove(String id) async {
    state = state.where((t) => t.id != id).toList();
    await _persist();
  }

  Future<void> _persist() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(
          _key, jsonEncode(state.map((t) => t.toMap()).toList()));
    } catch (_) {}
  }
}

/// Sounds the user saved from reels ("Use this audio") — prefs-persisted.
final savedSoundsProvider =
    StateNotifierProvider<SavedSoundsNotifier, List<String>>(SavedSoundsNotifier.new);
class SavedSoundsNotifier extends StateNotifier<List<String>> {
  static const _key = 'rz_saved_sounds';
  SavedSoundsNotifier(ref) : super([]) { _restore(); }
  Future<void> _restore() async {
    try { final p = await SharedPreferences.getInstance(); state = p.getStringList(_key) ?? []; } catch (_) {}
  }
  Future<void> _persist() async { try { final p = await SharedPreferences.getInstance(); await p.setStringList(_key, state); } catch (_) {} }
  void save(String name) { if (!state.contains(name)) { state = [name, ...state]; _persist(); } }
}

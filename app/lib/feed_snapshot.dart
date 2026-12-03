import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'package:shared_preferences/shared_preferences.dart';

/// Warm-start snapshot of the first For-you page, kept on the device so a cold
/// start renders the last feed instantly and revalidates in the background
/// instead of spinning over an empty screen (the repeat-loading complaint,
/// same pattern as the 0.5.14 instant post detail). The snapshot is
/// account-scoped, age-capped, size-capped and best-effort: a failed read or
/// write changes nothing visible. Every open still revalidates - the feed
/// refresh replaces the snapshot, and PostPage fetches its own copy, so
/// deleted or edited posts never persist as truth. Wiped on sign-out so one
/// member's feed is never handed to the next account on the device.
class FeedSnapshot {
  FeedSnapshot._();
  static const _key = 'feed_snapshot_v1';
  static const maxPosts = 12;
  static const maxAge = Duration(hours: 24);
  static const maxBytes = 384 * 1024;

  /// Tests opt in explicitly, like Session.homeBundleEnabled.
  static bool enabled = !Platform.environment.containsKey('FLUTTER_TEST');

  static String? _owner;
  static List<Map<String, dynamic>>? _posts;
  static DateTime _savedAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// Reads the stored snapshot into memory once per launch. Best effort: a
  /// corrupt or unreadable entry is dropped, never surfaced.
  static Future<void> prime() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key);
      if (raw == null) return;
      final j = jsonDecode(raw);
      if (j is! Map) return;
      final owner = j['owner'];
      final posts = j['posts'];
      final at = j['at'];
      if (owner is! String || posts is! List || at is! num) return;
      final decoded = posts.whereType<Map>().map((p) => p.cast<String, dynamic>()).toList();
      if (decoded.isEmpty) return;
      _owner = owner;
      _posts = decoded;
      _savedAt = DateTime.fromMillisecondsSinceEpoch(at.toInt());
    } catch (_) {}
  }

  /// The primed first page when it belongs to [ownerId] and is still fresh.
  static List<Map<String, dynamic>>? peek(String? ownerId) {
    if (!enabled) return null;
    final posts = _posts;
    if (ownerId == null || posts == null || _owner != ownerId) return null;
    if (DateTime.now().difference(_savedAt) > maxAge) return null;
    return posts;
  }

  /// Persists the server-supplied first page for [ownerId], trimmed to
  /// [maxPosts] and [maxBytes]. When even one post exceeds the budget the
  /// snapshot is skipped rather than stored incomplete.
  static Future<void> save(String? ownerId, List<Map<String, dynamic>> posts, {DateTime? at}) async {
    if (!enabled || ownerId == null || posts.isEmpty) return;
    final savedAt = at ?? DateTime.now();
    var keep = posts.take(maxPosts).toList();
    String encode() => jsonEncode({'owner': ownerId, 'at': savedAt.millisecondsSinceEpoch, 'posts': keep});
    var raw = encode();
    while (raw.length > maxBytes && keep.length > 1) {
      keep = keep.sublist(0, keep.length - 1);
      raw = encode();
    }
    if (raw.length > maxBytes) return;
    _owner = ownerId;
    _posts = keep;
    _savedAt = savedAt;
    try {
      await (await SharedPreferences.getInstance()).setString(_key, raw);
    } catch (_) {}
  }

  /// Simulates a relaunch in tests: the in-memory copy is gone but the stored
  /// entry survives, so only prime() can bring it back.
  @visibleForTesting
  static Future<void> wipeMemoryForTest() async {
    _owner = null;
    _posts = null;
    _savedAt = DateTime.fromMillisecondsSinceEpoch(0);
  }

  /// Sign-out and account replacement must not hand one member's feed to the next.
  static Future<void> wipe() async {
    _owner = null;
    _posts = null;
    _savedAt = DateTime.fromMillisecondsSinceEpoch(0);
    try {
      await (await SharedPreferences.getInstance()).remove(_key);
    } catch (_) {}
  }
}

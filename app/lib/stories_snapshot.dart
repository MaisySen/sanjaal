import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'package:shared_preferences/shared_preferences.dart';

/// Warm-start snapshot of the stories bar, kept on the device so a cold start
/// renders the last story rings instantly and revalidates in the background
/// instead of showing an empty row above the feed until the network answers
/// (the repeat-loading complaint, same pattern as FeedSnapshot). The snapshot
/// is account-scoped, age-capped, size-capped and best-effort: a failed read
/// or write changes nothing visible. Every open still revalidates - the
/// stories refresh replaces the snapshot, so expired or deleted stories never
/// persist as truth. Wiped on sign-out so one member's stories are never
/// handed to the next account on the device.
class StoriesSnapshot {
  StoriesSnapshot._();
  static const _key = 'stories_snapshot_v1';
  static const maxGroups = 10;
  static const maxAge = Duration(hours: 24);
  static const maxBytes = 256 * 1024;

  /// Tests opt in explicitly, like Session.homeBundleEnabled.
  static bool enabled = !Platform.environment.containsKey('FLUTTER_TEST');

  static String? _owner;
  static List<Map<String, dynamic>>? _groups;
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
      final groups = j['groups'];
      final at = j['at'];
      if (owner is! String || groups is! List || at is! num) return;
      final decoded = groups.whereType<Map>().map((g) => g.cast<String, dynamic>()).toList();
      if (decoded.isEmpty) return;
      _owner = owner;
      _groups = decoded;
      _savedAt = DateTime.fromMillisecondsSinceEpoch(at.toInt());
    } catch (_) {}
  }

  /// The primed story groups when they belong to [ownerId] and are still fresh.
  static List<Map<String, dynamic>>? peek(String? ownerId) {
    if (!enabled) return null;
    final groups = _groups;
    if (ownerId == null || groups == null || _owner != ownerId) return null;
    if (DateTime.now().difference(_savedAt) > maxAge) return null;
    return groups;
  }

  /// Persists the server-supplied story groups for [ownerId], trimmed to
  /// [maxGroups] and [maxBytes]. When even one group exceeds the budget the
  /// snapshot is skipped rather than stored incomplete.
  static Future<void> save(String? ownerId, List<Map<String, dynamic>> groups, {DateTime? at}) async {
    if (!enabled || ownerId == null || groups.isEmpty) return;
    final savedAt = at ?? DateTime.now();
    var keep = groups.take(maxGroups).toList();
    String encode() => jsonEncode({'owner': ownerId, 'at': savedAt.millisecondsSinceEpoch, 'groups': keep});
    var raw = encode();
    while (raw.length > maxBytes && keep.length > 1) {
      keep = keep.sublist(0, keep.length - 1);
      raw = encode();
    }
    if (raw.length > maxBytes) return;
    _owner = ownerId;
    _groups = keep;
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
    _groups = null;
    _savedAt = DateTime.fromMillisecondsSinceEpoch(0);
  }

  /// Sign-out and account replacement must not hand one member's stories to the next.
  static Future<void> wipe() async {
    _owner = null;
    _groups = null;
    _savedAt = DateTime.fromMillisecondsSinceEpoch(0);
    try {
      await (await SharedPreferences.getInstance()).remove(_key);
    } catch (_) {}
  }
}

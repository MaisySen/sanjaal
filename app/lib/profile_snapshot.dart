import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'package:shared_preferences/shared_preferences.dart';

/// Warm-start snapshot of recently viewed member profiles, kept on the device
/// so opening a profile renders the last-seen header instantly and revalidates
/// in the background instead of spinning over an empty page (the
/// repeat-loading complaint, same pattern as FeedSnapshot/InboxSnapshot). The
/// snapshot is viewer-scoped, age-capped, size-capped and best-effort: a
/// failed read or write changes nothing visible. Every open still revalidates
/// and actions (follow, message, block) stay gated on the live read, so a
/// stale snapshot can paint but never act. Wiped on sign-out so one member's
/// views are never handed to the next account on the device.
class ProfileSnapshot {
  ProfileSnapshot._();
  static const _key = 'profile_snapshot_v1';
  static const maxProfiles = 10;
  static const maxAge = Duration(hours: 24);
  static const maxBytes = 256 * 1024;

  /// Tests opt in explicitly, like Session.homeBundleEnabled.
  static bool enabled = !Platform.environment.containsKey('FLUTTER_TEST');

  static String? _owner;

  /// Insertion-ordered username -> profile; the oldest entry is trimmed first.
  static Map<String, Map<String, dynamic>> _profiles = {};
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
      final profiles = j['profiles'];
      final at = j['at'];
      if (owner is! String || profiles is! Map || at is! num) return;
      final decoded = <String, Map<String, dynamic>>{};
      profiles.forEach((k, v) {
        if (k is String && v is Map) decoded[k] = v.cast<String, dynamic>();
      });
      if (decoded.isEmpty) return;
      _owner = owner;
      _profiles = decoded;
      _savedAt = DateTime.fromMillisecondsSinceEpoch(at.toInt());
    } catch (_) {}
  }

  /// The primed profile for [username] when the snapshot belongs to
  /// [ownerId], is still fresh, and the entry really is that username's.
  static Map<String, dynamic>? peek(String? ownerId, String? username) {
    if (!enabled) return null;
    if (ownerId == null || username == null || _owner != ownerId) return null;
    if (DateTime.now().difference(_savedAt) > maxAge) return null;
    final profile = _profiles[username];
    if (profile == null || profile['username'] != username) return null;
    if (profile['public_id'] is! String || (profile['public_id'] as String).trim().isEmpty) return null;
    return profile;
  }

  /// Persists [profile] for [username] under [ownerId], trimming to
  /// [maxProfiles] and [maxBytes]. When even one profile exceeds the budget
  /// the snapshot is skipped rather than stored incomplete.
  static Future<void> save(String? ownerId, String username, Map<String, dynamic> profile, {DateTime? at}) async {
    if (!enabled || ownerId == null || username.trim().isEmpty) return;
    final savedAt = at ?? DateTime.now();
    final keep = Map<String, Map<String, dynamic>>.of(_profiles);
    keep.remove(username);
    keep[username] = profile;
    String encode() => jsonEncode({'owner': ownerId, 'at': savedAt.millisecondsSinceEpoch, 'profiles': keep});
    var raw = encode();
    while ((keep.length > maxProfiles || raw.length > maxBytes) && keep.isNotEmpty) {
      keep.remove(keep.keys.first);
      raw = encode();
    }
    if (raw.length > maxBytes || keep.isEmpty) return;
    _owner = ownerId;
    _profiles = keep;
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
    _profiles = {};
    _savedAt = DateTime.fromMillisecondsSinceEpoch(0);
  }

  /// Sign-out and account replacement must not hand one member's views to the next.
  static Future<void> wipe() async {
    _owner = null;
    _profiles = {};
    _savedAt = DateTime.fromMillisecondsSinceEpoch(0);
    try {
      await (await SharedPreferences.getInstance()).remove(_key);
    } catch (_) {}
  }
}

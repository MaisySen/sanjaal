import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'package:shared_preferences/shared_preferences.dart';

/// Warm-start snapshot of the Chats inbox, kept on the device so a cold start
/// renders the last conversation list instantly and revalidates in the
/// background instead of spinning over an empty screen (the repeat-loading
/// complaint, same pattern as FeedSnapshot). The snapshot is account-scoped,
/// age-capped, size-capped and best-effort: a failed read or write changes
/// nothing visible. Every open still revalidates - the inbox refresh replaces
/// the snapshot, so deleted or renamed conversations never persist as truth.
/// Only the non-archived view is stored. Wiped on sign-out so one member's
/// inbox is never handed to the next account on the device.
class InboxSnapshot {
  InboxSnapshot._();
  static const _key = 'inbox_snapshot_v1';
  static const maxConversations = 20;
  static const maxAge = Duration(hours: 24);
  static const maxBytes = 256 * 1024;

  /// Tests opt in explicitly, like Session.homeBundleEnabled.
  static bool enabled = !Platform.environment.containsKey('FLUTTER_TEST');

  static String? _owner;
  static List<Map<String, dynamic>>? _conversations;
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
      final conversations = j['conversations'];
      final at = j['at'];
      if (owner is! String || conversations is! List || at is! num) return;
      final decoded = conversations.whereType<Map>().map((c) => c.cast<String, dynamic>()).toList();
      if (decoded.isEmpty) return;
      _owner = owner;
      _conversations = decoded;
      _savedAt = DateTime.fromMillisecondsSinceEpoch(at.toInt());
    } catch (_) {}
  }

  /// The primed inbox when it belongs to [ownerId] and is still fresh.
  static List<Map<String, dynamic>>? peek(String? ownerId) {
    if (!enabled) return null;
    final conversations = _conversations;
    if (ownerId == null || conversations == null || _owner != ownerId) return null;
    if (DateTime.now().difference(_savedAt) > maxAge) return null;
    return conversations;
  }

  /// Persists the server-supplied inbox for [ownerId], trimmed to
  /// [maxConversations] and [maxBytes]. When even one conversation exceeds the
  /// budget the snapshot is skipped rather than stored incomplete.
  static Future<void> save(String? ownerId, List<Map<String, dynamic>> conversations, {DateTime? at}) async {
    if (!enabled || ownerId == null || conversations.isEmpty) return;
    final savedAt = at ?? DateTime.now();
    var keep = conversations.take(maxConversations).toList();
    String encode() => jsonEncode({'owner': ownerId, 'at': savedAt.millisecondsSinceEpoch, 'conversations': keep});
    var raw = encode();
    while (raw.length > maxBytes && keep.length > 1) {
      keep = keep.sublist(0, keep.length - 1);
      raw = encode();
    }
    if (raw.length > maxBytes) return;
    _owner = ownerId;
    _conversations = keep;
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
    _conversations = null;
    _savedAt = DateTime.fromMillisecondsSinceEpoch(0);
  }

  /// Sign-out and account replacement must not hand one member's inbox to the next.
  static Future<void> wipe() async {
    _owner = null;
    _conversations = null;
    _savedAt = DateTime.fromMillisecondsSinceEpoch(0);
    try {
      await (await SharedPreferences.getInstance()).remove(_key);
    } catch (_) {}
  }
}

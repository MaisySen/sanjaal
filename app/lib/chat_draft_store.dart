import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Explicit unsent text only. Never a delivery receipt, outbox or retry key.
class ChatDraft {
  ChatDraft(this.text, this.revision);
  final String text, revision;
  static ChatDraft decode(dynamic value) {
    if (value is! Map || value['version'] != 1 || value['text'] is! String ||
        (value['text'] as String).trim().isEmpty || (value['text'] as String).length > 4000 ||
        value['revision'] is! String || !RegExp(r'^[a-f0-9]{32}$').hasMatch(value['revision'])) {
      throw const FormatException('Unrecognized chat draft');
    }
    return ChatDraft(value['text'], value['revision']);
  }
}
class ChatDraftStore {
  const ChatDraftStore();
  static const _storage = FlutterSecureStorage();
  static final _tails = <String, Future<void>>{};
  String _key(String owner, String conversation) {
    if (owner.isEmpty || owner.length > 256 || conversation.isEmpty || conversation.length > 256) throw ArgumentError('Chat identity required');
    return 'chat_draft_v1_${sha256.convert(utf8.encode(jsonEncode([owner, conversation])))}';
  }
  Future<ChatDraft?> read(String owner, String conversation) async {
    final raw = await _storage.read(key: _key(owner, conversation));
    if (raw == null) return null;
    if (raw.length > 25000) throw const FormatException('Chat draft exceeds bound');
    return ChatDraft.decode(jsonDecode(raw));
  }
  Future<T> _serial<T>(String key, Future<T> Function() action) async {
    final work = (_tails[key] ?? Future<void>.value()).then((_) => action());
    final tail = work.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    _tails[key] = tail;
    try { return await work; } finally { if (identical(_tails[key], tail)) _tails.remove(key); }
  }
  Future<ChatDraft> save(String owner, String conversation, String text, {String? expectedRevision}) => _serial(_key(owner, conversation), () async {
    final old = await read(owner, conversation);
    if (old?.revision != expectedRevision) throw StateError('Saved text changed. Close and reopen Saved text.');
    final random = Random.secure();
    final revision = List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    final raw = jsonEncode({'version': 1, 'text': text, 'revision': revision});
    final draft = ChatDraft.decode(jsonDecode(raw));
    await _storage.write(key: _key(owner, conversation), value: raw);
    if (await _storage.read(key: _key(owner, conversation)) != raw) throw StateError('Saved text could not be verified');
    return draft;
  });
  Future<void> remove(String owner, String conversation, String revision) => _serial(_key(owner, conversation), () async {
    final old = await read(owner, conversation);
    if (old == null) return;
    if (old.revision != revision) throw StateError('Saved text changed. Close and reopen Saved text.');
    await _storage.delete(key: _key(owner, conversation));
    if (await _storage.read(key: _key(owner, conversation)) != null) throw StateError('Saved text deletion could not be verified');
  });
}

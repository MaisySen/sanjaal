// 0.5.16 warm-start batch 2: the Chats inbox and the stories bar render their
// last snapshot instantly on a cold start and revalidate in the background.
// Snapshots are account-scoped, age-capped, size-capped and wiped on sign-out.
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/chat_pages.dart';
import 'package:sanjaal/stories_page.dart';
import 'package:sanjaal/inbox_snapshot.dart';
import 'package:sanjaal/stories_snapshot.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'upload_center_test.dart' as h;

Map<String, dynamic> _convo(String id, String title) => {
      'public_id': id,
      'title': title,
      'type': 'direct',
      'last_message': null,
      'unread': 0,
    };

Map<String, dynamic> _group(String username, String itemId) => {
      'author': {'public_id': 'author-$username', 'username': username},
      'all_viewed': false,
      'items': [
        {'public_id': itemId},
      ],
    };

class _InboxSession extends Session {
  _InboxSession(this.gate) {
    user = {'public_id': 'reader', 'username': 'reader'};
  }
  final Completer<Map<String, dynamic>> gate;
  int inboxReads = 0;
  @override
  Future<dynamic> call(String method, String path, {Map<String, dynamic>? body, Map<String, String>? query}) async {
    if (path == '/stories') return {'data': <dynamic>[]};
    if (path == '/conversations') {
      inboxReads++;
      return gate.future;
    }
    return {'data': <dynamic>[]};
  }
}

class _StoriesSession extends Session {
  _StoriesSession(this.gate) {
    user = {'public_id': 'reader', 'username': 'reader'};
  }
  final Completer<Map<String, dynamic>> gate;
  int reads = 0;
  @override
  Future<dynamic> call(String method, String path, {Map<String, dynamic>? body, Map<String, String>? query}) async {
    if (path == '/stories') {
      reads++;
      return gate.future;
    }
    return {'data': <dynamic>[]};
  }
}

void main() {
  setUpAll(() async {
    final icons = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
    await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(File(icons).readAsBytesSync())))).load();
    final roboto = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf';
    await (FontLoader('Roboto')..addFont(Future.value(ByteData.sublistView(File(roboto).readAsBytesSync())))).load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    InboxSnapshot.enabled = true;
    StoriesSnapshot.enabled = true;
  });
  tearDown(() async {
    await InboxSnapshot.wipe();
    await StoriesSnapshot.wipe();
    InboxSnapshot.enabled = false;
    StoriesSnapshot.enabled = false;
  });

  testWidgets('inbox store: save then peek returns the list only for its owner', (t) async {
    await InboxSnapshot.save('me', [_convo('a', 'A'), _convo('b', 'B')]);
    expect(InboxSnapshot.peek('me')!.map((c) => c['public_id']), ['a', 'b']);
    expect(InboxSnapshot.peek('someone-else'), isNull, reason: 'another account never sees this inbox');
    expect(InboxSnapshot.peek(null), isNull);
  });

  testWidgets('inbox store: entries older than maxAge are not shown', (t) async {
    await InboxSnapshot.save('me', [_convo('old', 'Old')], at: DateTime.now().subtract(const Duration(hours: 25)));
    expect(InboxSnapshot.peek('me'), isNull);
  });

  testWidgets('inbox store: survives a relaunch through prime()', (t) async {
    await InboxSnapshot.save('me', [_convo('kept', 'Kept')]);
    await InboxSnapshot.wipeMemoryForTest();
    expect(InboxSnapshot.peek('me'), isNull, reason: 'memory alone must not be the source after relaunch');
    await InboxSnapshot.prime();
    expect(InboxSnapshot.peek('me')!.single['public_id'], 'kept');
  });

  testWidgets('inbox store: a list over the byte budget is skipped, not stored incomplete', (t) async {
    final huge = _convo('huge', 'Huge')..['last_message'] = {'body': 'x' * (InboxSnapshot.maxBytes + 100)};
    await InboxSnapshot.save('me', [huge]);
    expect(InboxSnapshot.peek('me'), isNull);
    await InboxSnapshot.save('me', [for (var i = 0; i < InboxSnapshot.maxConversations + 5; i++) _convo('c$i', 'Chat $i')]);
    expect(InboxSnapshot.peek('me')!.length, InboxSnapshot.maxConversations, reason: 'trimmed to the cap');
  });

  testWidgets('stories store: save then peek returns the groups only for their owner', (t) async {
    await StoriesSnapshot.save('me', [_group('alice', 's1'), _group('bob', 's2')]);
    expect(StoriesSnapshot.peek('me')!.map((g) => (g['author'] as Map)['username']), ['alice', 'bob']);
    expect(StoriesSnapshot.peek('someone-else'), isNull, reason: 'another account never sees these stories');
    expect(StoriesSnapshot.peek(null), isNull);
  });

  testWidgets('stories store: entries older than maxAge are not shown', (t) async {
    await StoriesSnapshot.save('me', [_group('old', 's-old')], at: DateTime.now().subtract(const Duration(hours: 25)));
    expect(StoriesSnapshot.peek('me'), isNull);
  });

  testWidgets('stories store: survives a relaunch through prime()', (t) async {
    await StoriesSnapshot.save('me', [_group('kept', 's-kept')]);
    await StoriesSnapshot.wipeMemoryForTest();
    expect(StoriesSnapshot.peek('me'), isNull, reason: 'memory alone must not be the source after relaunch');
    await StoriesSnapshot.prime();
    expect((StoriesSnapshot.peek('me')!.single['author'] as Map)['username'], 'kept');
  });

  testWidgets('stories store: groups over the byte budget are skipped, not stored incomplete', (t) async {
    final huge = _group('huge', 's-huge')..['items'] = [
        {'public_id': 's-huge', 'caption': 'x' * (StoriesSnapshot.maxBytes + 100)},
      ];
    await StoriesSnapshot.save('me', [huge]);
    expect(StoriesSnapshot.peek('me'), isNull);
    await StoriesSnapshot.save('me', [for (var i = 0; i < StoriesSnapshot.maxGroups + 5; i++) _group('u$i', 's$i')]);
    expect(StoriesSnapshot.peek('me')!.length, StoriesSnapshot.maxGroups, reason: 'trimmed to the cap');
  });

  testWidgets('inbox cold start renders the snapshot instantly and revalidates in the background', (t) async {
    final gate = Completer<Map<String, dynamic>>();
    final s = _InboxSession(gate);
    await InboxSnapshot.save('reader', [_convo('chat-warm', 'Warm conversation')]);
    await t.pumpWidget(MaterialApp(theme: ThemeData(fontFamily: 'Roboto'), home: ChatsPage(session: s)));
    await t.pump();
    expect(find.text('Warm conversation'), findsOneWidget, reason: 'snapshot visible before the network answers');
    expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'no spinner over the warm inbox');
    gate.complete({'data': [_convo('chat-live', 'Live conversation')]});
    await h.flush(t);
    expect(find.text('Live conversation'), findsOneWidget);
    expect(find.text('Warm conversation'), findsNothing, reason: 'the live inbox replaces the snapshot');
    expect(s.inboxReads, greaterThan(0), reason: 'every open still revalidates');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump();
  });

  testWidgets('another account gets no warm inbox', (t) async {
    final gate = Completer<Map<String, dynamic>>();
    final s = _InboxSession(gate);
    await InboxSnapshot.save('someone-else', [_convo('chat-warm', 'Warm conversation')]);
    await t.pumpWidget(MaterialApp(theme: ThemeData(fontFamily: 'Roboto'), home: ChatsPage(session: s)));
    await t.pump();
    expect(find.text('Warm conversation'), findsNothing);
    gate.complete({'data': [_convo('chat-live', 'Live conversation')]});
    await h.flush(t);
    expect(find.text('Live conversation'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump();
  });

  testWidgets('a successful inbox read becomes the next cold start snapshot', (t) async {
    final gate = Completer<Map<String, dynamic>>()..complete({'data': [_convo('srv', 'Served conversation')]});
    final s = _InboxSession(gate);
    await t.pumpWidget(MaterialApp(theme: ThemeData(fontFamily: 'Roboto'), home: ChatsPage(session: s)));
    await h.flush(t);
    expect(find.text('Served conversation'), findsOneWidget);
    expect(InboxSnapshot.peek('reader')!.map((c) => c['public_id']), ['srv']);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump();
  });

  testWidgets('stories bar renders the snapshot instantly and revalidates in the background', (t) async {
    final gate = Completer<Map<String, dynamic>>();
    final s = _StoriesSession(gate);
    await StoriesSnapshot.save('reader', [_group('warmuser', 'st-warm')]);
    await t.pumpWidget(MaterialApp(theme: ThemeData(fontFamily: 'Roboto'), home: Scaffold(body: StoriesBar(session: s))));
    await t.pump();
    expect(find.text('warmuser'), findsOneWidget, reason: 'snapshot rings visible before the network answers');
    gate.complete({'data': [_group('liveuser', 'st-live')]});
    await h.flush(t);
    expect(find.text('liveuser'), findsOneWidget);
    expect(find.text('warmuser'), findsNothing, reason: 'the live stories replace the snapshot');
    expect(s.reads, greaterThan(0), reason: 'every open still revalidates');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump();
  });

  testWidgets('another account gets no warm stories', (t) async {
    final gate = Completer<Map<String, dynamic>>();
    final s = _StoriesSession(gate);
    await StoriesSnapshot.save('someone-else', [_group('warmuser', 'st-warm')]);
    await t.pumpWidget(MaterialApp(theme: ThemeData(fontFamily: 'Roboto'), home: Scaffold(body: StoriesBar(session: s))));
    await t.pump();
    expect(find.text('warmuser'), findsNothing);
    gate.complete({'data': [_group('liveuser', 'st-live')]});
    await h.flush(t);
    expect(find.text('liveuser'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump();
  });

  testWidgets('a successful stories read becomes the next cold start snapshot', (t) async {
    final gate = Completer<Map<String, dynamic>>()..complete({'data': [_group('served', 'st-served')]});
    final s = _StoriesSession(gate);
    await t.pumpWidget(MaterialApp(theme: ThemeData(fontFamily: 'Roboto'), home: Scaffold(body: StoriesBar(session: s))));
    await h.flush(t);
    expect(find.text('served'), findsOneWidget);
    expect(StoriesSnapshot.peek('reader')!.map((g) => (g['author'] as Map)['username']), ['served']);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump();
  });

  test('sign-out wipes both snapshots', () async {
    final s = Session(unregisterPush: (_) async {});
    await http.runWithClient(() async {
      await s.login('fixture', 'fixture');
      await InboxSnapshot.save('me', [_convo('warm', 'Warm')]);
      await StoriesSnapshot.save('me', [_group('warm', 'st-warm')]);
      expect(InboxSnapshot.peek('me'), isNotNull);
      expect(StoriesSnapshot.peek('me'), isNotNull);
      await s.logout();
      expect(InboxSnapshot.peek('me'), isNull, reason: 'sign-out hands no inbox to the next account');
      expect(StoriesSnapshot.peek('me'), isNull, reason: 'sign-out hands no stories to the next account');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('inbox_snapshot_v1'), isNull);
      expect(prefs.getString('stories_snapshot_v1'), isNull);
    }, () => MockClient((r) async {
      if (r.url.path.endsWith('/oauth/token')) return h.json({'access_token': 'fixture', 'refresh_token': 'grant', 'expires_in': 3600});
      if (r.url.path.endsWith('/auth/me')) return h.json({'user': {'public_id': 'me', 'username': 'fixture'}});
      return h.json({'data': []});
    }));
  });
}

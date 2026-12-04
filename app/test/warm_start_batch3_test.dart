// 0.5.17 warm-start batch 3: the notifications list renders its last
// snapshot instantly on a cold start and revalidates in the background.
// The snapshot is account-scoped, age-capped, size-capped and wiped on
// sign-out, same contract as the feed/inbox/stories snapshots.
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/notifications_page.dart';
import 'package:sanjaal/notifications_snapshot.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'upload_center_test.dart' as h;

Map<String, dynamic> _notif(String actor, {String type = 'like'}) => {
      'public_id': 'n-$actor-$type',
      'type': type,
      'actor': actor,
      'text': 'a post',
      'post_id': 'post-1',
      'created_at': DateTime.now().toIso8601String(),
    };

class _NotifSession extends Session {
  _NotifSession(this.gate) {
    user = {'public_id': 'reader', 'username': 'reader'};
  }
  final Completer<Map<String, dynamic>> gate;
  int reads = 0;
  @override
  Future<dynamic> call(String method, String path, {Map<String, dynamic>? body, Map<String, String>? query}) async {
    if (path == '/notifications') {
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
    NotificationsSnapshot.enabled = true;
  });
  tearDown(() async {
    await NotificationsSnapshot.wipe();
    NotificationsSnapshot.enabled = false;
  });

  testWidgets('notifications store: save then peek returns the list only for its owner', (t) async {
    await NotificationsSnapshot.save('me', [_notif('alice'), _notif('bob', type: 'follow')]);
    expect(NotificationsSnapshot.peek('me')!.map((n) => n['actor']), ['alice', 'bob']);
    expect(NotificationsSnapshot.peek('someone-else'), isNull, reason: 'another account never sees these notifications');
    expect(NotificationsSnapshot.peek(null), isNull);
  });

  testWidgets('notifications store: entries older than maxAge are not shown', (t) async {
    await NotificationsSnapshot.save('me', [_notif('old')], at: DateTime.now().subtract(const Duration(hours: 25)));
    expect(NotificationsSnapshot.peek('me'), isNull);
  });

  testWidgets('notifications store: survives a relaunch through prime()', (t) async {
    await NotificationsSnapshot.save('me', [_notif('kept')]);
    await NotificationsSnapshot.wipeMemoryForTest();
    expect(NotificationsSnapshot.peek('me'), isNull, reason: 'memory alone must not be the source after relaunch');
    await NotificationsSnapshot.prime();
    expect(NotificationsSnapshot.peek('me')!.single['actor'], 'kept');
  });

  testWidgets('notifications store: a list over the byte budget is skipped, not stored incomplete', (t) async {
    final huge = _notif('huge')..['text'] = 'x' * (NotificationsSnapshot.maxBytes + 100);
    await NotificationsSnapshot.save('me', [huge]);
    expect(NotificationsSnapshot.peek('me'), isNull);
    await NotificationsSnapshot.save('me', [for (var i = 0; i < NotificationsSnapshot.maxItems + 5; i++) _notif('u$i')]);
    expect(NotificationsSnapshot.peek('me')!.length, NotificationsSnapshot.maxItems, reason: 'trimmed to the cap');
  });

  testWidgets('notifications cold start renders the snapshot instantly and revalidates in the background', (t) async {
    final gate = Completer<Map<String, dynamic>>();
    final s = _NotifSession(gate);
    await NotificationsSnapshot.save('reader', [_notif('warmuser')]);
    await t.pumpWidget(MaterialApp(theme: ThemeData(fontFamily: 'Roboto'), home: NotificationsPage(session: s)));
    await t.pump();
    expect(find.textContaining('warmuser'), findsOneWidget, reason: 'snapshot visible before the network answers');
    expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'no spinner over the warm list');
    gate.complete({'data': [_notif('liveuser')]});
    await h.flush(t);
    expect(find.textContaining('liveuser'), findsOneWidget);
    expect(find.textContaining('warmuser'), findsNothing, reason: 'the live list replaces the snapshot');
    expect(s.reads, greaterThan(0), reason: 'every open still revalidates');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump();
  });

  testWidgets('another account gets no warm notifications', (t) async {
    final gate = Completer<Map<String, dynamic>>();
    final s = _NotifSession(gate);
    await NotificationsSnapshot.save('someone-else', [_notif('warmuser')]);
    await t.pumpWidget(MaterialApp(theme: ThemeData(fontFamily: 'Roboto'), home: NotificationsPage(session: s)));
    await t.pump();
    expect(find.textContaining('warmuser'), findsNothing);
    gate.complete({'data': [_notif('liveuser')]});
    await h.flush(t);
    expect(find.textContaining('liveuser'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump();
  });

  testWidgets('a successful notifications read becomes the next cold start snapshot', (t) async {
    final gate = Completer<Map<String, dynamic>>()..complete({'data': [_notif('served')]});
    final s = _NotifSession(gate);
    await t.pumpWidget(MaterialApp(theme: ThemeData(fontFamily: 'Roboto'), home: NotificationsPage(session: s)));
    await h.flush(t);
    expect(find.textContaining('served'), findsOneWidget);
    expect(NotificationsSnapshot.peek('reader')!.map((n) => n['actor']), ['served']);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump();
  });

  test('sign-out wipes the notifications snapshot', () async {
    final s = Session(unregisterPush: (_) async {});
    await http.runWithClient(() async {
      await s.login('fixture', 'fixture');
      await NotificationsSnapshot.save('me', [_notif('warm')]);
      expect(NotificationsSnapshot.peek('me'), isNotNull);
      await s.logout();
      expect(NotificationsSnapshot.peek('me'), isNull, reason: 'sign-out hands no notifications to the next account');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('notifications_snapshot_v1'), isNull);
    }, () => MockClient((r) async {
      if (r.url.path.endsWith('/oauth/token')) return h.json({'access_token': 'fixture', 'refresh_token': 'grant', 'expires_in': 3600});
      if (r.url.path.endsWith('/auth/me')) return h.json({'user': {'public_id': 'me', 'username': 'fixture'}});
      return h.json({'data': []});
    }));
  });
}

// 0.5.15 warm-start batch: the For-you feed renders its last snapshot
// instantly on a cold start and revalidates in the background. Snapshots are
// account-scoped, age-capped, size-capped and wiped on sign-out.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sanjaal/api.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sanjaal/feed_page.dart';
import 'package:sanjaal/feed_snapshot.dart';

import 'upload_center_test.dart' as h;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FeedSnapshot.enabled = true;
  });
  tearDown(() async {
    await FeedSnapshot.wipe();
    FeedSnapshot.enabled = false;
  });

  testWidgets('store: save then peek returns the page only for its owner', (t) async {
    await FeedSnapshot.save('me', [h.post('a'), h.post('b')]);
    expect(FeedSnapshot.peek('me')!.map((p) => p['public_id']), ['a', 'b']);
    expect(FeedSnapshot.peek('someone-else'), isNull, reason: 'another account never sees this feed');
    expect(FeedSnapshot.peek(null), isNull);
  });

  testWidgets('store: entries older than maxAge are not shown', (t) async {
    await FeedSnapshot.save('me', [h.post('old')], at: DateTime.now().subtract(const Duration(hours: 25)));
    expect(FeedSnapshot.peek('me'), isNull);
  });

  testWidgets('store: survives a relaunch through prime()', (t) async {
    await FeedSnapshot.save('me', [h.post('kept')]);
    await FeedSnapshot.wipeMemoryForTest();
    expect(FeedSnapshot.peek('me'), isNull, reason: 'memory alone must not be the source after relaunch');
    await FeedSnapshot.prime();
    expect(FeedSnapshot.peek('me')!.single['public_id'], 'kept');
  });

  testWidgets('store: a page over the byte budget is skipped, not stored incomplete', (t) async {
    final huge = h.post('huge')..['body'] = 'x' * (FeedSnapshot.maxBytes + 100);
    await FeedSnapshot.save('me', [huge]);
    expect(FeedSnapshot.peek('me'), isNull);
    await FeedSnapshot.save('me', [for (var i = 0; i < FeedSnapshot.maxPosts + 5; i++) h.post('p$i')]);
    expect(FeedSnapshot.peek('me')!.length, FeedSnapshot.maxPosts, reason: 'trimmed to the cap');
  });

  testWidgets('cold start renders the snapshot instantly and revalidates in the background', (t) async {
    final gate = Completer<http.Response>();
    await h.fixture(t, (s, c) async {
      await FeedSnapshot.save('me', [h.post('warm')]);
      await t.pumpWidget(MaterialApp(home: Scaffold(body: FeedList(session: s, query: const {'kind': 'post'}))));
      await t.pump();
      expect(find.text('Confirmed warm'), findsOneWidget, reason: 'snapshot visible before the network answers');
      gate.complete(h.json({'data': [h.post('live')], 'next_cursor': null}));
      await h.flush(t);
      expect(find.text('Confirmed live'), findsOneWidget);
      expect(find.text('Confirmed warm'), findsNothing, reason: 'the live page replaces the snapshot');
      expect(t.takeException(), isNull);
    }, respond: (r) async {
      if (r.url.path.endsWith('/posts')) return gate.future;
      return h.json({'data': [], 'next_cursor': null});
    });
  });

  testWidgets('another account gets no warm start', (t) async {
    final gate = Completer<http.Response>();
    await h.fixture(t, (s, c) async {
      await FeedSnapshot.save('someone-else', [h.post('warm')]);
      await t.pumpWidget(MaterialApp(home: Scaffold(body: FeedList(session: s, query: const {'kind': 'post'}))));
      await t.pump();
      expect(find.text('Confirmed warm'), findsNothing);
      gate.complete(h.json({'data': [h.post('live')], 'next_cursor': null}));
      await h.flush(t);
      expect(find.text('Confirmed live'), findsOneWidget);
      expect(t.takeException(), isNull);
    }, respond: (r) async {
      if (r.url.path.endsWith('/posts')) return gate.future;
      return h.json({'data': [], 'next_cursor': null});
    });
  });

  testWidgets('a successful first page becomes the next cold start snapshot', (t) async {
    await h.fixture(t, (s, c) async {
      await t.pumpWidget(MaterialApp(home: Scaffold(body: FeedList(session: s, query: const {'kind': 'post'}))));
      await h.flush(t);
      expect(find.text('Confirmed srv'), findsOneWidget);
      expect(FeedSnapshot.peek('me')!.map((p) => p['public_id']), ['srv']);
      expect(t.takeException(), isNull);
    }, respond: (r) async {
      if (r.url.path.endsWith('/posts')) return h.json({'data': [h.post('srv')], 'next_cursor': null});
      return h.json({'data': [], 'next_cursor': null});
    });
  });

  test('sign-out wipes the snapshot', () async {
    final s = Session(unregisterPush: (_) async {});
    await http.runWithClient(() async {
      await s.login('fixture', 'fixture');
      await FeedSnapshot.save('me', [h.post('warm')]);
      expect(FeedSnapshot.peek('me'), isNotNull);
      await s.logout();
      expect(FeedSnapshot.peek('me'), isNull, reason: 'sign-out hands nothing to the next account');
      final stored = (await SharedPreferences.getInstance()).getString('feed_snapshot_v1');
      expect(stored, isNull);
    }, () => MockClient((r) async {
      if (r.url.path.endsWith('/oauth/token')) return h.json({'access_token': 'fixture', 'refresh_token': 'grant', 'expires_in': 3600});
      if (r.url.path.endsWith('/auth/me')) return h.json({'user': {'public_id': 'me', 'username': 'fixture'}});
      return h.json({'data': []});
    }));
  });
}

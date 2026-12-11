// Focused regression tests for the publish experience: destination-switch
// position retention, mid-upload progress persistence, and strip retry.
// Synthetic HTTP only. No live post, notification or device upload.
import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/main.dart';
import 'package:sanjaal/upload_center.dart';
import 'package:sanjaal/glass_nav.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> flush(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await t.pump(const Duration(milliseconds: 100));
  }
}

http.Response json(Object data) => http.Response(jsonEncode(data), 200);

Map<String, dynamic> ownPost(String id) => {'public_id': id, 'kind': 'post', 'body': 'Confirmed $id', 'media': [], 'author': {'public_id': 'me', 'username': 'fixture'}, 'likes_count': 0, 'comments_count': 0};

Map<String, dynamic> feedPost(String id) => {'public_id': id, 'kind': 'post', 'body': 'Position fixture $id', 'author': {'public_id': 'u2', 'username': 'asha', 'name': 'Asha'}, 'created_at': '2026-11-17T00:00:00Z', 'media': [], 'hashtags': [], 'comments_count': 0, 'likes_count': 0};

Future<void> fixture(WidgetTester t, Future<void> Function(Session, List<Uri>) run, {Future<http.Response?> Function(http.Request)? onRequest}) async {
  SharedPreferences.setMockInitialValues({});
  final reads = <Uri>[];
  await http.runWithClient(() async {
    final s = Session();
    await s.login('fixture', 'not-a-password');
    await run(s, reads);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  }, () => MockClient((r) async {
    if (r.url.path.endsWith('/oauth/token')) return json({'access_token': 'fixture', 'expires_in': 3600});
    if (r.url.path.endsWith('/auth/me')) return json({'features': {'protected_stories': true, 'upload_intents': true}, 'user': {'public_id': 'me', 'username': 'fixture', 'name': 'Fixture member'}});
    reads.add(r.url);
    final custom = await onRequest?.call(r);
    if (custom != null) return custom;
    if (r.url.path.endsWith('/users/fixture')) return json({'user': {'public_id': 'me', 'username': 'fixture', 'name': 'Fixture member'}});
    if (r.url.path.endsWith('/wallet')) return json({'balance': 0, 'entries': [], 'topup': {}});
    return json({'data': [], 'next_cursor': null, 'unread_messages': 0});
  }));
}

Future<void> select(WidgetTester t, String name) async {
  await t.tap(find.descendant(of: find.byType(GlassNavBar), matching: find.byTooltip(name)));
  await flush(t);
}

/// Opens the Create sheet from the Home app bar, starts a text post and
/// returns once the composer is gone and the upload job owns the draft.
Future<void> composeTextPost(WidgetTester t, String body) async {
  await t.tap(find.byTooltip('Post'));
  await t.pumpAndSettle();
  await t.tap(find.text('Post').last);
  await t.pump();
  await t.pumpAndSettle();
  await t.enterText(find.byType(TextField), body);
  await t.pump();
  await t.tap(find.widgetWithText(FilledButton, 'Post'));
  await flush(t);
}

void main() {
  testWidgets('Following sub-tab selection and scroll position survive a Home-Reels round trip', (t) async {
    await fixture(t, (s, reads) async {
      s.homeBundleEnabled = true;
      await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), home: HomeShell(session: s)));
      await flush(t);
      await t.tap(find.text('Following'));
      await flush(t);
      expect(find.text('Position fixture fp0'), findsOneWidget, reason: 'the Following list loaded');
      final list = find.descendant(of: find.byKey(const PageStorageKey('following')), matching: find.byType(Scrollable)).first;
      await t.drag(list, const Offset(0, -900));
      await flush(t);
      double offset() => t.state<ScrollableState>(list).position.pixels;
      final before = offset();
      expect(before, greaterThan(200));
      final homeReads = reads.where((u) => u.path.endsWith('/home')).length;
      final followingReads = reads.where((u) => u.queryParameters['scope'] == 'following').length;
      expect(followingReads, 1);
      await select(t, 'Reels');
      await select(t, 'Home');
      // The header now draws a segmented capsule instead of a TabBar; the same
      // DefaultTabController still owns the selected sub-tab, so read it there.
      final tabs = t.element(find.byType(TabBarView));
      expect(DefaultTabController.maybeOf(tabs)?.index, 1, reason: 'returning to Home keeps the Following sub-tab');
      expect(offset(), before, reason: 'returning to Home keeps the Following reading position');
      expect(reads.where((u) => u.queryParameters['scope'] == 'following').length, followingReads, reason: 'return makes no new Following request');
      expect(reads.where((u) => u.path.endsWith('/home')).length, homeReads, reason: 'return makes no new bundled Home request');
      expect(t.takeException(), isNull);
    }, onRequest: (r) async {
      if (r.url.path.endsWith('/home')) {
        return json({'feed': {'data': [for (var i = 0; i < 30; i++) feedPost('p$i')], 'next_cursor': null}, 'stories': {'data': []}, 'unread_messages': 0});
      }
      if (r.url.queryParameters['scope'] == 'following') {
        return json({'data': [for (var i = 0; i < 30; i++) feedPost('fp$i')], 'next_cursor': null});
      }
      if (r.url.queryParameters['kind'] == 'reel') {
        return json({'data': [for (var i = 0; i < 4; i++) {...feedPost('r$i'), 'kind': 'reel'}], 'next_cursor': null});
      }
      return null;
    });
  });

  testWidgets('mid-upload progress survives a Home-Reels round trip and completes without a resend', (t) async {
    final reply = Completer<http.Response>();
    var writes = 0;
    await fixture(t, (s, reads) async {
      final center = UploadCenter.of(s);
      await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), home: HomeShell(session: s)));
      await flush(t);
      await composeTextPost(t, 'Progress persistence draft');
      expect(center.busy, isTrue);
      expect(writes, 1);
      // Mid-flight progress: the request is sent and the reply is still open.
      s.uploadProgress.value = 0.4;
      await t.pump();
      double? shown() => t.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value;
      expect(find.text('Uploading... Keep the app open.'), findsOneWidget);
      expect(shown(), 0.4);
      await select(t, 'Reels');
      expect(center.busy, isTrue, reason: 'the job keeps running under another destination');
      expect(find.text('Uploading... Keep the app open.'), findsOneWidget, reason: 'progress stays visible over Reels');
      expect(shown(), 0.4, reason: 'progress value is retained, not reset');
      expect(writes, 1, reason: 'navigation never resends');
      await select(t, 'Home');
      expect(find.text('Uploading... Keep the app open.'), findsOneWidget);
      expect(shown(), 0.4);
      reply.complete(json({'post': ownPost('keep')}));
      await flush(t);
      expect(center.busy, isFalse);
      expect(center.error, isNull);
      expect(center.result?['public_id'], 'keep');
      expect(find.text('Confirmed keep'), findsOneWidget, reason: 'the confirmed post appears without a manual refresh');
      expect(writes, 1);
      expect(t.takeException(), isNull);
    }, onRequest: (r) async {
      if (r.method == 'POST' && r.url.path.endsWith('/posts')) {
        writes++;
        expect(r.body, contains('Progress persistence draft'));
        return reply.future;
      }
      if (r.url.queryParameters['kind'] == 'reel') {
        return json({'data': [for (var i = 0; i < 4; i++) {...feedPost('r$i'), 'kind': 'reel'}], 'next_cursor': null});
      }
      return null;
    });
  });

  testWidgets('strip Try again re-sends the immutable draft and confirms it in place', (t) async {
    var writes = 0;
    final bodies = <String>[];
    await fixture(t, (s, reads) async {
      final center = UploadCenter.of(s);
      await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), home: HomeShell(session: s)));
      await flush(t);
      await composeTextPost(t, 'Retry regression draft');
      expect(center.error, isNotNull, reason: 'the lost reply surfaces as a strip error');
      expect(center.canRetry, isTrue);
      final tryAgain = find.descendant(of: find.byType(UploadStrip), matching: find.text('Try again'));
      expect(tryAgain, findsOneWidget);
      await t.tap(tryAgain);
      await flush(t);
      expect(writes, 2, reason: 'retry sends the draft again');
      expect(bodies.length, 2);
      String normalize(String b) => b.replaceAll(RegExp(r'dart-http-boundary-[^\r\n]+'), 'BOUNDARY');
      expect(normalize(bodies[0]), normalize(bodies[1]), reason: 'retry re-sends the immutable original body and intent (boundaries are per-request random)');
      expect(center.error, isNull);
      expect(center.result?['public_id'], 'again');
      expect(find.text('Confirmed again'), findsOneWidget, reason: 'the retried post appears without a manual refresh');
      expect(t.takeException(), isNull);
    }, onRequest: (r) async {
      if (r.method == 'POST' && r.url.path.endsWith('/posts')) {
        bodies.add(r.body);
        if (++writes == 1) throw http.ClientException('fixture reply lost');
        return json({'post': ownPost('again')});
      }
      return null;
    });
  });
}

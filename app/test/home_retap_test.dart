// Home-tab retap: scrolls the visible feed to the top, keeps the For
// you/Following subtab and loaded posts, and never refetches. Fixtures only.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/feed_page.dart';
import 'package:sanjaal/main.dart' show buildTheme;

import 'upload_center_test.dart' as h;

http.Response _json(Object o) => http.Response(jsonEncode(o), 200, headers: {'content-type': 'application/json'});

void main() {
  setUpAll(() async {
    for (final p in [
      ('Roboto', '${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf'),
      ('NotoDev', 'assets/fonts/NotoSansDevanagari.ttf'),
      ('MaterialIcons', '${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),
    ]) {
      final f = File(p.$2);
      if (f.existsSync()) {
        final l = FontLoader(p.$1)..addFont(Future.value(ByteData.sublistView(Uint8List.fromList(f.readAsBytesSync()))));
        await l.load();
      }
    }
  });

  testWidgets('Home retap scrolls the visible feed to the top without refetching', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var feedReads = 0;
    Map<String, Object> post(int i) => {
          'public_id': 'p$i',
          'kind': 'post',
          'body': 'Fixture post number $i with enough text to fill a card.',
          'media': <Object>[],
          'author': {'public_id': 'a$i', 'username': 'asha', 'name': 'Asha Gurung'},
          'likes_count': 0,
          'comments_count': 0,
          'created_at': DateTime.now().toUtc().subtract(Duration(minutes: i + 1)).toIso8601String(),
        };
    await h.fixture(t, (s, c) async {
      final pageKey = GlobalKey<FeedPageState>();
      await t.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light, fontFamily: 'Roboto', fontFamilyFallback: const ['NotoDev']),
        home: FeedPage(key: pageKey, session: s, onCompose: () async {}),
      ));
      await h.flush(t);
      final list = t.state<FeedListState>(find.byType(FeedList).first);
      // Scroll well down the feed.
      for (var i = 0; i < 12; i++) {
        await t.drag(find.byType(FeedList).first, const Offset(0, -400));
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(list.scroll.position.pixels, greaterThan(0));
      final readsBefore = feedReads;
      pageKey.currentState!.scrollActiveToTop();
      await t.pumpAndSettle();
      expect(list.scroll.position.pixels, 0);
      expect(feedReads, readsBefore, reason: 'retap must not refetch');
      // The For you subtab and its posts are still there.
      expect(find.text('For you'), findsOneWidget);
      expect(find.textContaining('Fixture post number 0'), findsOneWidget);
      expect(t.takeException(), isNull);
    }, respond: (r) async {
      if (r.url.path.endsWith('/posts')) {
        feedReads++;
        return _json({'data': [for (var i = 0; i < 20; i++) post(i)], 'next_cursor': null});
      }
      return _json({'data': [], 'next_cursor': null, 'balance': 0, 'entries': [], 'unread_messages': 0});
    });
  });
}

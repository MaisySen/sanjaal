// Offline reel metadata continuity with no decoder/network media.
import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/reels_page.dart';

import 'upload_center_test.dart' as h;

void main() {
  testWidgets('same reel refresh reconciles comment count and following', (
    t,
  ) async {
    await h.fixture(t, (s, c) async {
      var reel = {
        ...h.post('same'),
        'kind': 'reel',
        'author': {
          'public_id': 'other',
          'username': 'other',
          'following': false,
        },
        'comments_count': 2,
      };
      final revision = ValueNotifier(0);
      addTearDown(revision.dispose);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<int>(
              valueListenable: revision,
              builder: (_, v, _) => ReelItem(
                session: s,
                reel: reel,
                playing: false,
                muted: true,
                onToggleMute: () {},
              ),
            ),
          ),
        ),
      );
      await h.flush(t);
      expect(find.byTooltip('2'), findsOneWidget);
      expect(find.text('Follow'), findsOneWidget);
      reel = {
        ...reel,
        'comments_count': 7,
        'author': {
          'public_id': 'other',
          'username': 'other',
          'following': true,
        },
      };
      revision.value++;
      await h.flush(t);
      expect(find.byTooltip('7'), findsOneWidget);
      expect(find.text('Following'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });
  testWidgets('late reel comment count respects newer refresh', (t) async {
    final pending = Completer<http.Response>();
    await h.fixture(
      t,
      (s, c) async {
        var reel = {...h.post('same'), 'kind': 'reel', 'comments_count': 2};
        final revision = ValueNotifier(0);
        addTearDown(revision.dispose);
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ValueListenableBuilder<int>(
                valueListenable: revision,
                builder: (_, v, _) => ReelItem(
                  session: s,
                  reel: reel,
                  playing: false,
                  muted: true,
                  onToggleMute: () {},
                ),
              ),
            ),
          ),
        );
        await h.flush(t);
        await t.tap(find.byTooltip('2'));
        await h.flush(t);
        await t.tap(find.byTooltip('Close comments'));
        await h.flush(t);
        reel = {...reel, 'comments_count': 9};
        revision.value++;
        await h.flush(t);
        expect(find.byTooltip('9'), findsOneWidget);
        pending.complete(
          h.json({
            'post': {...reel, 'comments_count': 3},
          }),
        );
        await h.flush(t);
        expect(find.byTooltip('9'), findsOneWidget);
        expect(find.byTooltip('3'), findsNothing);
        expect(t.takeException(), isNull);
      },
      respond: (r) async => r.url.path.endsWith('/comments')
          ? h.json({'data': [], 'next_cursor': null})
          : pending.future,
    );
  });
  testWidgets('failed follow uses newer refreshed relationship', (t) async {
    final pending = Completer<http.Response>();
    await h.fixture(t, (s, c) async {
      var reel = {
        ...h.post('same'),
        'kind': 'reel',
        'author': {
          'public_id': 'other',
          'username': 'other',
          'following': false,
        },
      };
      final revision = ValueNotifier(0);
      addTearDown(revision.dispose);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<int>(
              valueListenable: revision,
              builder: (_, v, _) => ReelItem(
                session: s,
                reel: reel,
                playing: false,
                muted: true,
                onToggleMute: () {},
              ),
            ),
          ),
        ),
      );
      await h.flush(t);
      await t.tap(find.text('Follow'));
      await h.flush(t);
      reel = {
        ...reel,
        'author': {
          'public_id': 'other',
          'username': 'other',
          'following': true,
        },
      };
      revision.value++;
      await h.flush(t);
      expect(find.text('Following'), findsOneWidget);
      pending.complete(h.json({'message': 'Fixture response failed'}, 503));
      await h.flush(t);
      expect(find.text('Following'), findsOneWidget);
      expect(find.text('Follow'), findsNothing);
      expect(t.takeException(), isNull);
    }, respond: (r) async => pending.future);
  });
}

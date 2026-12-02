// Offline post sheet ownership, no actual comment send.
import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/feed_page.dart';
import 'package:sanjaal/reels_page.dart';

import 'upload_center_test.dart' as h;

class Routes extends NavigatorObserver {
  int pushes = 0;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushes++;
    super.didPush(route, previousRoute);
  }
}

void main() {
  testWidgets('comment sheet opens once and reopens after close', (t) async {
    await h.fixture(
      t,
      (s, c) async {
        final routes = Routes();
        await t.pumpWidget(
          MaterialApp(
            navigatorObservers: [routes],
            home: Scaffold(
              body: PostCard(
                session: s,
                post: {...h.post('one'), 'comments_count': 2},
                onRemoved: () {},
              ),
            ),
          ),
        );
        await h.flush(t);
        final open = t
            .widget<TextButton>(find.widgetWithText(TextButton, '2'))
            .onPressed!;
        open();
        open();
        await h.flush(t);
        await t.pumpAndSettle();
        expect(routes.pushes, 2);
        expect(find.byType(CommentsSheet), findsOneWidget);
        open();
        await h.flush(t);
        expect(routes.pushes, 2);
        await t.tap(find.byTooltip('Close comments'));
        await h.flush(t);
        await t.pumpAndSettle();
        open();
        await h.flush(t);
        await t.pumpAndSettle();
        expect(routes.pushes, 3);
        await t.tap(find.byTooltip('Close comments'));
        await h.flush(t);
        expect(t.takeException(), isNull);
      },
      respond: (r) async => r.url.path.endsWith('/comments')
          ? h.json({'data': [], 'next_cursor': null})
          : h.json({
              'post': {...h.post('one'), 'comments_count': 2},
            }),
    );
  });
  testWidgets('reopen while old count pending keeps newer count', (t) async {
    final old = Completer<http.Response>();
    var reads = 0;
    await h.fixture(
      t,
      (s, c) async {
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: PostCard(
                session: s,
                post: {...h.post('one'), 'comments_count': 2},
                onRemoved: () {},
              ),
            ),
          ),
        );
        await h.flush(t);
        final open = t
            .widget<TextButton>(find.widgetWithText(TextButton, '2'))
            .onPressed!;
        open();
        await h.flush(t);
        await t.tap(find.byTooltip('Close comments'));
        await h.flush(t);
        open();
        await h.flush(t);
        expect(find.byType(CommentsSheet), findsOneWidget);
        await t.tap(find.byTooltip('Close comments'));
        await h.flush(t);
        expect(find.widgetWithText(TextButton, '9'), findsOneWidget);
        old.complete(
          h.json({
            'post': {...h.post('one'), 'comments_count': 3},
          }),
        );
        await h.flush(t);
        expect(find.widgetWithText(TextButton, '9'), findsOneWidget);
        expect(t.takeException(), isNull);
      },
      respond: (r) async {
        if (r.url.path.endsWith('/comments')) {
          return h.json({'data': [], 'next_cursor': null});
        }
        return ++reads == 1
            ? old.future
            : h.json({
                'post': {...h.post('one'), 'comments_count': 9},
              });
      },
    );
  });
  testWidgets('reel comments opens once and reopens while old count pending', (
    t,
  ) async {
    final old = Completer<http.Response>();
    var reads = 0;
    await h.fixture(
      t,
      (s, c) async {
        final routes = Routes();
        await t.pumpWidget(
          MaterialApp(
            navigatorObservers: [routes],
            home: Scaffold(
              body: ReelItem(
                session: s,
                reel: {...h.post('one'), 'kind': 'reel', 'comments_count': 2},
                playing: false,
                muted: true,
                onToggleMute: () {},
              ),
            ),
          ),
        );
        await h.flush(t);
        final open = t
            .widget<IconButton>(
              find.byWidgetPredicate(
                (w) => w is IconButton && w.tooltip == '2',
              ),
            )
            .onPressed!;
        open();
        open();
        await h.flush(t);
        await t.pumpAndSettle();
        expect(routes.pushes, 2);
        await t.tap(find.byTooltip('Close comments'));
        await h.flush(t);
        open();
        await h.flush(t);
        await t.pumpAndSettle();
        expect(routes.pushes, 3);
        await t.tap(find.byTooltip('Close comments'));
        await h.flush(t);
        expect(find.byTooltip('9'), findsOneWidget);
        old.complete(
          h.json({
            'post': {...h.post('one'), 'comments_count': 3},
          }),
        );
        await h.flush(t);
        expect(find.byTooltip('9'), findsOneWidget);
        expect(t.takeException(), isNull);
      },
      respond: (r) async {
        if (r.url.path.endsWith('/comments')) {
          return h.json({'data': [], 'next_cursor': null});
        }
        return ++reads == 1
            ? old.future
            : h.json({
                'post': {...h.post('one'), 'comments_count': 9},
              });
      },
    );
  });
}

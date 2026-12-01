// Offline profile-grid destination continuity only.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/feed_page.dart';
import 'package:sanjaal/post_page.dart';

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
  testWidgets('grid post opens once then reopens after Back', (t) async {
    await h.fixture(
      t,
      (s, c) async {
        final routes = Routes();
        final key = GlobalKey<FeedListState>();
        await t.pumpWidget(
          MaterialApp(
            navigatorObservers: [routes],
            home: Scaffold(
              body: FeedList(
                key: key,
                session: s,
                query: const {'username': 'fixture'},
                grid: true,
              ),
            ),
          ),
        );
        await h.flush(t);
        final open = t
            .widget<InkWell>(
              find
                  .ancestor(
                    of: find.text('Confirmed grid-post'),
                    matching: find.byType(InkWell),
                  )
                  .first,
            )
            .onTap!;
        open();
        open();
        await h.flush(t);
        await t.pumpAndSettle();
        expect(routes.pushes, 2);
        expect(find.byType(PostPage), findsOneWidget);
        open();
        await h.flush(t);
        expect(routes.pushes, 2);
        await t.pageBack();
        await t.pumpAndSettle();
        open();
        await h.flush(t);
        await t.pumpAndSettle();
        expect(routes.pushes, 3);
        await t.pageBack();
        await t.pumpAndSettle();
        key.currentState!.posts.clear();
        open();
        await h.flush(t);
        expect(routes.pushes, 3);
        expect(t.takeException(), isNull);
      },
      respond: (r) async => r.url.path.endsWith('/posts/grid-post')
          ? h.json({'post': h.post('grid-post')})
          : h.json({
              'data': [h.post('grid-post')],
              'next_cursor': null,
            }),
    );
  });
  testWidgets('delete in grid detail removes origin tile on Back', (t) async {
    await h.fixture(
      t,
      (s, c) async {
        final key = GlobalKey<FeedListState>();
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: FeedList(
                key: key,
                session: s,
                query: const {'username': 'fixture'},
                grid: true,
              ),
            ),
          ),
        );
        await h.flush(t);
        await t.tap(find.text('Confirmed grid-post'));
        await h.flush(t);
        await t.pumpAndSettle();
        await t.tap(find.byType(PopupMenuButton<String>));
        await t.pumpAndSettle();
        await t.tap(find.text('Delete'));
        await t.pumpAndSettle();
        await t.tap(find.widgetWithText(FilledButton, 'Delete'));
        await h.flush(t);
        expect(find.text('Post unavailable'), findsOneWidget);
        await t.pageBack();
        await t.pumpAndSettle();
        expect(key.currentState!.posts, isEmpty);
        expect(find.text('Confirmed grid-post'), findsNothing);
        expect(t.takeException(), isNull);
      },
      respond: (r) async => r.url.path.endsWith('/posts/grid-post')
          ? h.json({'post': h.post('grid-post')})
          : h.json({
              'data': [h.post('grid-post')],
              'next_cursor': null,
            }),
    );
  });
  for (final retire in [false, true]) {
    testWidgets(
      'detail visibility callback respects retired=$retire grid owner',
      (t) async {
        var listReads = 0;
        await h.fixture(
          t,
          (s, c) async {
            final key = GlobalKey<FeedListState>();
            await t.pumpWidget(
              MaterialApp(
                home: Scaffold(
                  body: FeedList(
                    key: key,
                    session: s,
                    query: const {'username': 'fixture'},
                    grid: true,
                  ),
                ),
              ),
            );
            await h.flush(t);
            await t.tap(find.text('Confirmed grid-post'));
            await h.flush(t);
            await t.pumpAndSettle();
            final callback = t
                .widget<PostPage>(find.byType(PostPage))
                .onVisibilityChanged!;
            expect(listReads, 1);
            if (retire) {
              s.user = {'public_id': 'other', 'username': 'other'};
              s.notifyListeners();
              await h.flush(t);
            }
            await t.pageBack();
            await t.pumpAndSettle();
            expect(listReads, 1);
            if (retire) {
              key.currentState!.posts.add(h.post('replacement'));
            }
            callback();
            await h.flush(t);
            expect(
              key.currentState!.posts.map((p) => p['public_id']),
              retire ? ['replacement'] : isEmpty,
            );
            expect(t.takeException(), isNull);
          },
          respond: (r) async {
            if (r.url.path.endsWith('/posts/grid-post')) {
              return h.json({'post': h.post('grid-post')});
            }
            listReads++;
            return h.json({
              'data': [h.post('grid-post')],
              'next_cursor': null,
            });
          },
        );
      },
    );
  }
}

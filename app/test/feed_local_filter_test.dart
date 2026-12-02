// Offline local publication filtering. No actual publication/network.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/feed_page.dart';
import 'package:sanjaal/api.dart';

import 'upload_center_test.dart' as h;

void main() {
  testWidgets('hashtag feed merges only matching locally confirmed posts', (
    t,
  ) async {
    await h.fixture(t, (s, c) async {
      final key = GlobalKey<FeedListState>();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FeedList(
              key: key,
              session: s,
              query: const {'hashtag': '#TARGET'},
            ),
          ),
        ),
      );
      await h.flush(t);
      expect(
        c.start(
          'post',
          () async => {
            ...h.post('unrelated'),
            'hashtags': ['different'],
          },
        ),
        isTrue,
      );
      await h.flush(t);
      expect(key.currentState!.posts, isEmpty);
      await key.currentState!.load(refresh: true);
      await h.flush(t);
      expect(key.currentState!.posts, isEmpty);
      expect(
        c.start(
          'post',
          () async => {
            ...h.post('matching'),
            'hashtags': ['target'],
          },
        ),
        isTrue,
      );
      await h.flush(t);
      expect(key.currentState!.posts.map((p) => p['public_id']), ['matching']);
      await key.currentState!.load(refresh: true);
      await h.flush(t);
      expect(key.currentState!.posts.map((p) => p['public_id']), ['matching']);
      expect(t.takeException(), isNull);
    });
  });
  testWidgets('deleted locally confirmed post does not return on refresh', (
    t,
  ) async {
    await h.fixture(t, (s, c) async {
      final key = GlobalKey<FeedListState>();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FeedList(key: key, session: s, query: const {'kind': 'post'}),
          ),
        ),
      );
      await h.flush(t);
      expect(c.start('post', () async => h.post('remove-me')), isTrue);
      await h.flush(t);
      expect(find.text('Confirmed remove-me'), findsOneWidget);
      await t.tap(find.byType(PopupMenuButton<String>));
      await t.pumpAndSettle();
      await t.tap(find.text('Delete'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Delete'));
      await h.flush(t);
      expect(find.text('Confirmed remove-me'), findsNothing);
      await key.currentState!.load(refresh: true);
      await h.flush(t);
      expect(find.text('Confirmed remove-me'), findsNothing);
      expect(c.confirmedPosts, isEmpty);
      expect(t.takeException(), isNull);
    });
  });
  testWidgets('failed delete retains local confirmation until retry succeeds', (
    t,
  ) async {
    var attempts = 0;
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
                query: const {'kind': 'post'},
              ),
            ),
          ),
        );
        await h.flush(t);
        expect(c.start('post', () async => h.post('retry-delete')), isTrue);
        await h.flush(t);
        Future<void> remove() async {
          await t.tap(find.byType(PopupMenuButton<String>));
          await t.pumpAndSettle();
          await t.tap(find.text('Delete'));
          await t.pumpAndSettle();
          await t.tap(find.widgetWithText(FilledButton, 'Delete'));
          await h.flush(t);
        }

        await remove();
        expect(c.confirmedPosts.single['public_id'], 'retry-delete');
        expect(find.text('Confirmed retry-delete'), findsOneWidget);
        await key.currentState!.load(refresh: true);
        await h.flush(t);
        expect(find.text('Confirmed retry-delete'), findsOneWidget);
        await remove();
        expect(c.confirmedPosts, isEmpty);
        await key.currentState!.load(refresh: true);
        await h.flush(t);
        expect(find.text('Confirmed retry-delete'), findsNothing);
        expect(attempts, 2);
        expect(t.takeException(), isNull);
      },
      respond: (r) async {
        if (r.method == 'DELETE' && ++attempts == 1) {
          throw ApiError('Fixture delete failed.');
        }
        return h.json({'data': [], 'next_cursor': null});
      },
    );
  });
  testWidgets('Following keeps my confirmed post through empty stale refresh', (
    t,
  ) async {
    await h.fixture(t, (s, c) async {
      final key = GlobalKey<FeedListState>();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FeedList(
              key: key,
              session: s,
              query: const {'kind': 'post', 'scope': 'following'},
            ),
          ),
        ),
      );
      await h.flush(t);
      expect(c.start('post', () async => h.post('my-new-post')), isTrue);
      await h.flush(t);
      expect(key.currentState!.posts.map((p) => p['public_id']), [
        'my-new-post',
      ]);
      await key.currentState!.load(refresh: true);
      await h.flush(t);
      expect(key.currentState!.posts.map((p) => p['public_id']), [
        'my-new-post',
      ]);
      expect(t.takeException(), isNull);
    });
  });
}

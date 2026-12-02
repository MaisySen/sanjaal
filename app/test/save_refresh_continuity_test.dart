// Offline save mutation and refresh interaction only.
import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/feed_page.dart';

import 'upload_center_test.dart' as h;

void main() {
  testWidgets('failed save does not overwrite newer refreshed saved state', (
    t,
  ) async {
    final pending = Completer<http.Response>();
    await h.fixture(t, (s, c) async {
      var post = {...h.post('same'), 'saved': false};
      final revision = ValueNotifier(0);
      addTearDown(revision.dispose);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<int>(
              valueListenable: revision,
              builder: (_, v, _) =>
                  PostCard(session: s, post: post, onRemoved: () {}),
            ),
          ),
        ),
      );
      await h.flush(t);
      await t.tap(find.byType(PopupMenuButton<String>));
      await t.pumpAndSettle();
      await t.tap(find.text('Save'));
      await h.flush(t);
      post = {...post, 'saved': true};
      revision.value++;
      await h.flush(t);
      pending.complete(h.json({'message': 'Fixture failure'}, 503));
      await h.flush(t);
      await t.tap(find.byType(PopupMenuButton<String>));
      await t.pumpAndSettle();
      expect(find.text('Remove from saved'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
    }, respond: (r) async => pending.future);
  });
  for (final initiallySaved in [false, true]) {
    for (final malformed in [false, true]) {
      testWidgets(
        'failed save rolls back and retries malformed=$malformed saved=$initiallySaved',
        (t) async {
          var attempts = 0;
          await h.fixture(
            t,
            (s, c) async {
              await t.pumpWidget(
                MaterialApp(
                  home: Scaffold(
                    body: PostCard(
                      session: s,
                      post: {...h.post('same'), 'saved': initiallySaved},
                      onRemoved: () {},
                    ),
                  ),
                ),
              );
              await h.flush(t);
              Future<void> choose(String label) async {
                await t.tap(find.byType(PopupMenuButton<String>));
                await t.pumpAndSettle();
                await t.tap(find.text(label));
                await h.flush(t);
              }

              await choose(initiallySaved ? 'Remove from saved' : 'Save');
              expect(attempts, 1);
              await choose(initiallySaved ? 'Remove from saved' : 'Save');
              expect(attempts, 2);
              await t.tap(find.byType(PopupMenuButton<String>));
              await t.pumpAndSettle();
              expect(
                find.text(initiallySaved ? 'Save' : 'Remove from saved'),
                findsOneWidget,
              );
              await t.binding.handlePopRoute();
              await t.pumpAndSettle();
              expect(t.takeException(), isNull);
            },
            respond: (r) async {
              expect(r.method, initiallySaved ? 'DELETE' : 'POST');
              attempts++;
              return attempts == 1
                  ? (malformed
                        ? http.Response('not-json', 200)
                        : h.json({'message': 'Fixture failure'}, 503))
                  : h.json({'saved': !initiallySaved});
            },
          );
        },
      );
    }
  }
}

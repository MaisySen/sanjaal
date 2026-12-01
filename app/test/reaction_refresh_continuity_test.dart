// Offline server refresh contract, no live reactions.
import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/reactions.dart';
import 'package:sanjaal/feed_page.dart';

import 'upload_center_test.dart' as h;

void main() {
  testWidgets('refreshed same post shows current reaction and count', (
    t,
  ) async {
    await h.fixture(t, (s, c) async {
      var post = {...h.post('same'), 'likes_count': 2, 'my_reaction': null};
      final revision = ValueNotifier(0);
      addTearDown(revision.dispose);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<int>(
              valueListenable: revision,
              builder: (_, v, _) => ReactionButton(session: s, post: post),
            ),
          ),
        ),
      );
      await h.flush(t);
      expect(find.text('2'), findsOneWidget);
      post = {...post, 'likes_count': 7, 'my_reaction': 'love'};
      revision.value++;
      await h.flush(t);
      expect(find.text('7'), findsOneWidget);
      expect(find.text('❤️'), findsOneWidget);
      expect(find.text('2'), findsNothing);
    });
  });
  testWidgets(
    'refresh during reaction keeps pending intent until confirmation',
    (t) async {
      final pending = Completer<http.Response>();
      await h.fixture(t, (s, c) async {
        var post = {...h.post('same'), 'likes_count': 2, 'my_reaction': null};
        final revision = ValueNotifier(0);
        addTearDown(revision.dispose);
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ValueListenableBuilder<int>(
                valueListenable: revision,
                builder: (_, v, _) => ReactionButton(session: s, post: post),
              ),
            ),
          ),
        );
        await h.flush(t);
        await t.tap(find.byType(InkWell));
        await h.flush(t);
        expect(find.text('3'), findsOneWidget);
        post = {...post, 'likes_count': 9, 'my_reaction': null};
        revision.value++;
        await h.flush(t);
        expect(find.text('3'), findsOneWidget);
        expect(find.text('❤️'), findsOneWidget);
        pending.complete(h.json({'likes_count': 10, 'my_reaction': 'love'}));
        await h.flush(t);
        expect(find.text('10'), findsOneWidget);
        expect(find.text('❤️'), findsOneWidget);
        expect(t.takeException(), isNull);
      }, respond: (r) async => pending.future);
    },
  );
  testWidgets('refreshed post card shows current comment count', (t) async {
    await h.fixture(t, (s, c) async {
      var post = {...h.post('same'), 'comments_count': 2};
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
      expect(find.widgetWithText(TextButton, '2'), findsOneWidget);
      post = {...post, 'comments_count': 7};
      revision.value++;
      await h.flush(t);
      expect(find.widgetWithText(TextButton, '7'), findsOneWidget);
      expect(find.widgetWithText(TextButton, '2'), findsNothing);
    });
  });
  testWidgets(
    'late comments-close count cannot overwrite newer refreshed post',
    (t) async {
      final pending = Completer<http.Response>();
      await h.fixture(
        t,
        (s, c) async {
          var post = {...h.post('same'), 'comments_count': 2};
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
          await t.tap(find.widgetWithText(TextButton, '2'));
          await h.flush(t);
          await t.tap(find.byTooltip('Close comments'));
          await h.flush(t);
          post = {...post, 'comments_count': 9};
          revision.value++;
          await h.flush(t);
          expect(find.widgetWithText(TextButton, '9'), findsOneWidget);
          pending.complete(
            h.json({
              'post': {...post, 'comments_count': 3},
            }),
          );
          await h.flush(t);
          expect(find.widgetWithText(TextButton, '9'), findsOneWidget);
          expect(find.widgetWithText(TextButton, '3'), findsNothing);
          expect(t.takeException(), isNull);
        },
        respond: (r) async => r.url.path.endsWith('/comments')
            ? h.json({'data': [], 'next_cursor': null})
            : pending.future,
      );
    },
  );
  testWidgets('failed pending reaction uses newer refreshed server state', (
    t,
  ) async {
    final pending = Completer<http.Response>();
    await h.fixture(t, (s, c) async {
      var post = {...h.post('same'), 'likes_count': 2, 'my_reaction': null};
      final revision = ValueNotifier(0);
      addTearDown(revision.dispose);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<int>(
              valueListenable: revision,
              builder: (_, v, _) => ReactionButton(session: s, post: post),
            ),
          ),
        ),
      );
      await h.flush(t);
      await t.tap(find.byType(InkWell));
      await h.flush(t);
      post = {...post, 'likes_count': 9, 'my_reaction': null};
      revision.value++;
      await h.flush(t);
      pending.complete(h.json({'message': 'Fixture rejected'}, 422));
      await h.flush(t);
      expect(find.text('9'), findsOneWidget);
      expect(find.text('2'), findsNothing);
      expect(find.text('❤️'), findsNothing);
      expect(t.takeException(), isNull);
    }, respond: (r) async => pending.future);
  });
  for(final receipt in [<String,dynamic>{},{'my_reaction':'unknown','likes_count':3},{'my_reaction':'love','likes_count':-1}]){
    testWidgets('malformed reaction receipt does not replace known state $receipt',(t)async{
      await h.fixture(t,(session,_)async{
        await t.pumpWidget(MaterialApp(home:Scaffold(body:ReactionButton(session:session,post:{...h.post('same'),'likes_count':2,'my_reaction':null}))));
        await h.flush(t);await t.tap(find.byType(InkWell));await h.flush(t);
        expect(find.text('2'),findsOneWidget);expect(find.text('❤️'),findsNothing);
        expect(t.takeException(),isNull);
      },respond:(_)async=>h.json(receipt));
    });
  }

}

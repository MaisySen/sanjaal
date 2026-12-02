// Offline story ring refresh contract only.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/stories_page.dart';
import 'package:sanjaal/api.dart';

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
  for(final bad in [null,{},[true]]) {
    testWidgets('invalid story items retain the previous ring $bad',(t)async{
      final revision=ValueNotifier(0);addTearDown(revision.dispose);var reads=0;
      await h.fixture(t,(s,c)async{
        await t.pumpWidget(MaterialApp(home:Scaffold(body:ValueListenableBuilder<int>(valueListenable:revision,builder:(_,v,_)=>StoriesBar(session:s,contentRevision:v)))));await h.flush(t);
        expect(find.text('asha'),findsOneWidget);
        revision.value++;await h.flush(t);expect(t.takeException(),isNull);
        expect(find.text('asha'),findsOneWidget);expect(find.text('bina'),findsNothing);expect(find.text('Stories could not be loaded.'),findsOneWidget);
        await t.tap(find.text('Try again'));await h.flush(t);expect(reads,3);expect(find.text('bina'),findsOneWidget);expect(find.text('Stories could not be loaded.'),findsNothing);
      },respond:(r)async{reads++;return h.json({'data':[{'author':{'public_id':'friend','username':reads==1?'asha':'bina'},'items':reads==2?bad:[],'all_viewed':false}]});});
    });
  }
  testWidgets('malformed refresh retains loaded story ring and permits retry', (
    t,
  ) async {
    var reads = 0;
    final revision = ValueNotifier(0);
    addTearDown(revision.dispose);
    await h.fixture(
      t,
      (s, c) async {
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ValueListenableBuilder<int>(
                valueListenable: revision,
                builder: (_, v, _) =>
                    StoriesBar(session: s, contentRevision: v),
              ),
            ),
          ),
        );
        await h.flush(t);
        expect(find.text('asha'), findsOneWidget);
        expect(
          c.start(
            'story',
            () async => {
              'public_id': 'local-story',
              'url': 'https://fixture.invalid/local.png',
              'type': 'image',
            },
          ),
          isTrue,
        );
        await h.flush(t);
        expect(c.confirmedStories.single['public_id'], 'local-story');
        expect(find.text('Your story'), findsOneWidget);
        revision.value++;
        await h.flush(t);
        expect(t.takeException(), isNull);
        expect(find.text('asha'), findsOneWidget);
        expect(find.text('Stories could not be loaded.'), findsOneWidget);
        expect(find.text('Your story'), findsOneWidget);
        expect(c.confirmedStories.single['public_id'], 'local-story');
        await t.tap(find.text('Try again'));
        await h.flush(t);
        expect(reads, 3);
        expect(find.text('bina'), findsOneWidget);
        expect(find.text('Your story'), findsOneWidget);
        expect(c.confirmedStories.length, 1);
        expect(find.text('Stories could not be loaded.'), findsNothing);
        expect(t.takeException(), isNull);
      },
      respond: (r) async {
        reads++;
        return h.json({
          'data': [
            {
              'author': reads == 2
                  ? []
                  : {
                      'public_id': 'friend',
                      'username': reads == 1 ? 'asha' : 'bina',
                    },
              'items': [],
              'all_viewed': false,
            },
          ],
        });
      },
    );
  });
  testWidgets('story ring opens once and allows reopen after Back', (t) async {
    await h.fixture(
      t,
      (s, c) async {
        final routes = Routes();
        await t.pumpWidget(
          MaterialApp(
            navigatorObservers: [routes],
            home: Scaffold(body: StoriesBar(session: s)),
          ),
        );
        await h.flush(t);
        final open = t
            .widget<InkWell>(
              find
                  .ancestor(
                    of: find.text('asha'),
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
        open();
        await h.flush(t);
        expect(routes.pushes, 2);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        await h.flush(t);
        open();
        await h.flush(t);
        expect(routes.pushes, 2);
        final again = t
            .widget<InkWell>(
              find
                  .ancestor(
                    of: find.text('asha'),
                    matching: find.byType(InkWell),
                  )
                  .first,
            )
            .onTap!;
        again();
        await h.flush(t);
        await t.pumpAndSettle();
        expect(routes.pushes, 3);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      },
      respond: (r) async => h.json({
        'data': [
          {
            'author': {'public_id': 'friend', 'username': 'asha'},
            'items': [
              {
                'public_id': 'one',
                'caption': 'Fixture story',
                'created_at': '2026-11-20T00:00:00Z',
                'type': 'image',
                'protected_media': true,
                'url': 'https://unrelated.invalid/private.png',
              },
            ],
          },
        ],
      }),
    );
  });
  testWidgets('deleted local story is not merged back after viewer return', (
    t,
  ) async {
    await h.fixture(t, (s, c) async {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: StoriesBar(session: s)),
        ),
      );
      await h.flush(t);
      expect(
        c.start(
          'story',
          () async => {
            'public_id': 'local-one',
            'type': 'image',
            'protected_media': true,
            'url': 'https://unrelated.invalid/private.png',
            'created_at': '2026-11-20T00:00:00Z',
            'caption': 'Local story',
          },
        ),
        isTrue,
      );
      await h.flush(t);
      await t.tap(find.text('Your story'));
      await h.flush(t);
      await t.pumpAndSettle();
      expect(find.byType(StoryViewer), findsOneWidget);
      await t.tap(find.byTooltip('Delete story'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(TextButton, 'Delete'));
      await h.flush(t);
      await t.pumpAndSettle();
      expect(find.byType(StoryViewer), findsNothing);
      expect(c.confirmedStories, isEmpty);
      expect(t.takeException(), isNull);
    });
  });
  testWidgets('failed story delete keeps original until explicit retry', (
    t,
  ) async {
    var deletes = 0;
    await h.fixture(
      t,
      (s, c) async {
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(body: StoriesBar(session: s)),
          ),
        );
        await h.flush(t);
        expect(
          c.start(
            'story',
            () async => {
              'public_id': 'retry-story',
              'type': 'image',
              'protected_media': true,
              'url': 'https://unrelated.invalid/private.png',
              'created_at': '2026-11-20T00:00:00Z',
              'caption': 'Original story',
            },
          ),
          isTrue,
        );
        await h.flush(t);
        await t.tap(find.text('Your story'));
        await h.flush(t);
        await t.pumpAndSettle();
        Future<void> remove() async {
          await t.tap(find.byTooltip('Delete story'));
          await t.pumpAndSettle();
          await t.tap(find.widgetWithText(TextButton, 'Delete'));
          await h.flush(t);
          await t.pumpAndSettle();
        }

        await remove();
        expect(c.confirmedStories.single['public_id'], 'retry-story');
        expect(find.byType(StoryViewer), findsOneWidget);
        await remove();
        expect(c.confirmedStories, isEmpty);
        expect(find.byType(StoryViewer), findsNothing);
        expect(deletes, 2);
        expect(t.takeException(), isNull);
      },
      respond: (r) async {
        if (r.method == 'DELETE' && ++deletes == 1) {
          throw ApiError('Fixture delete failed.');
        }
        return h.json({'data': []});
      },
    );
  });
}

// Synthetic covered tab actions. No actual compose/profile writes.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/feed_page.dart';
import 'package:sanjaal/profile_pages.dart';

import 'upload_center_test.dart' as h;

void main() {
  for (final home in [true, false]) {
    testWidgets(
      '${home ? 'Home' : 'Me'} covered compose callback waits for route return',
      (t) async {
        var opens = 0;
        final nav = GlobalKey<NavigatorState>();
        await h.fixture(t, (s, c) async {
          Future<void> compose() async {
            opens++;
          }

          await t.pumpWidget(
            MaterialApp(
              navigatorKey: nav,
              home: home
                  ? FeedPage(session: s, onCompose: compose)
                  : MePage(session: s, onCompose: compose),
            ),
          );
          await h.flush(t);
          final open = t
              .widget<IconButton>(
                find.byWidgetPredicate(
                  (w) => w is IconButton && w.tooltip == 'Post',
                ),
              )
              .onPressed!;
          nav.currentState!.push(
            MaterialPageRoute(
              builder: (_) => const Scaffold(body: Text('Current screen')),
            ),
          );
          await t.pumpAndSettle();
          open();
          await h.flush(t);
          expect(opens, 0);
          nav.currentState!.pop();
          await t.pumpAndSettle();
          open();
          await h.flush(t);
          expect(opens, 1);
          expect(t.takeException(), isNull);
        });
      },
    );
  }
  for (final home in [true, false]) {
    testWidgets(
      '${home ? 'Home search' : 'Me settings'} covered callback does not replace current screen',
      (t) async {
        final nav = GlobalKey<NavigatorState>();
        await h.fixture(t, (s, c) async {
          await t.pumpWidget(
            MaterialApp(
              navigatorKey: nav,
              home: home
                  ? FeedPage(session: s, onCompose: () async {})
                  : MePage(session: s),
            ),
          );
          await h.flush(t);
          final open = t
              .widget<IconButton>(
                find.byWidgetPredicate(
                  (w) =>
                      w is IconButton &&
                      w.tooltip == (home ? 'Search' : 'Settings'),
                ),
              )
              .onPressed!;
          nav.currentState!.push(
            MaterialPageRoute(
              builder: (_) => const Scaffold(body: Text('Current screen')),
            ),
          );
          await t.pumpAndSettle();
          open();
          await h.flush(t);
          await t.pumpAndSettle();
          expect(find.text('Current screen'), findsOneWidget);
          nav.currentState!.pop();
          await t.pumpAndSettle();
          open();
          await h.flush(t);
          await t.pumpAndSettle();
          expect(nav.currentState!.canPop(), isTrue);
          nav.currentState!.pop();
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
        });
      },
    );
  }
}

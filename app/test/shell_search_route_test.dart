// Offline shell navigation only. No account/device effects.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/main.dart';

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
  testWidgets('home header search opens once and reopens after Back', (t) async {
    await h.fixture(t, (s, c) async {
      final routes = Routes();
      await t.pumpWidget(
        MaterialApp(
          navigatorObservers: [routes],
          home: HomeShell(session: s),
        ),
      );
      await h.flush(t);
      final open = t.widget<IconButton>(find.ancestor(of: find.byTooltip('Search'), matching: find.byType(IconButton)).first).onPressed!;
      open();
      open();
      await h.flush(t);
      await t.pumpAndSettle();
      expect(routes.pushes, 2);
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
      expect(t.takeException(), isNull);
    });
  });
  testWidgets(
    'home header search rejects externally covered callback and different owner',
    (t) async {
      await h.fixture(t, (s, c) async {
        final nav = GlobalKey<NavigatorState>();
        final routes = Routes();
        await t.pumpWidget(
          MaterialApp(
            navigatorKey: nav,
            navigatorObservers: [routes],
            home: HomeShell(session: s),
          ),
        );
        await h.flush(t);
        final open = t.widget<IconButton>(find.ancestor(of: find.byTooltip('Search'), matching: find.byType(IconButton)).first).onPressed!;
        nav.currentState!.push(
          MaterialPageRoute(
            builder: (_) => const Scaffold(body: Text('Current route')),
          ),
        );
        await t.pumpAndSettle();
        open();
        await h.flush(t);
        expect(routes.pushes, 2);
        expect(find.text('Current route'), findsOneWidget);
        nav.currentState!.pop();
        await t.pumpAndSettle();
        s.user = {'public_id': 'other', 'username': 'other'};
        s.notifyListeners();
        await h.flush(t);
        open();
        await h.flush(t);
        expect(routes.pushes, 2);
        expect(t.takeException(), isNull);
      });
    },
  );
}

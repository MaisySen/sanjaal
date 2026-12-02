import 'dart:convert';

// Synthetic route callbacks only. No service activation or external requests.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/discovery_route.dart';
import 'package:sanjaal/discovery_page.dart';
import 'package:sanjaal/discovery_contract.dart';
import 'package:sanjaal/discovery_preview.dart';
import 'package:sanjaal/post_page.dart';
import 'package:sanjaal/discovery_paging.dart';
import 'package:sanjaal/search_page.dart';

class Routes extends NavigatorObserver {
  int pushes = 0;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushes++;
  }
}

void main() {
  testWidgets('removed Discovery tile cannot open through retained callback', (
    t,
  ) async {
    final session = Session()
      ..user = {'public_id': 'reader', 'username': 'reader'};
    final routes = Routes();
    final tile = DiscoveryTile(
      id: 'removed',
      caption: 'Removed tile',
      preview: DiscoveryPreview(
        url: Uri.parse('https://fixture.invalid/removed.png'),
        video: false,
      ),
    );
    var present = true;
    await t.pumpWidget(
      MaterialApp(
        navigatorObservers: [routes],
        home: DiscoveryRoute(
          session: session,
          imageProvider: (_) => MemoryImage(
            base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jR5kAAAAASUVORK5CYII=',
            ),
          ),
          read: (_, _) async => DiscoveryPageData(
            items: present ? [tile] : [],
            nextCursor: null,
            version: 'fixture',
          ),
        ),
      ),
    );
    await t.pump();
    await t.pumpAndSettle();
    final page = t.widget<DiscoveryPage>(find.byType(DiscoveryPage));
    final old = page.onOpen;
    expect(page.pager.items.single, same(tile));
    present = false;
    await page.pager.reset({});
    await t.pumpAndSettle();
    old(tile);
    await t.pumpAndSettle();
    expect(routes.pushes, 1);
    expect(find.byType(PostPage), findsNothing);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets(
    'Discovery Search callback opens once and rejects covered stale callback',
    (t) async {
      final session = Session()
        ..user = {'public_id': 'reader', 'username': 'reader'};
      final routes = Routes();
      await t.pumpWidget(
        MaterialApp(
          navigatorObservers: [routes],
          home: DiscoveryRoute(
            session: session,
            read: (_, _) async => DiscoveryPageData(
              items: [],
              nextCursor: null,
              version: 'fixture',
            ),
          ),
        ),
      );
      await t.pump();
      await t.pumpAndSettle();
      final open = t.widget<DiscoveryPage>(find.byType(DiscoveryPage)).onSearch;
      open();
      open();
      await t.pumpAndSettle();
      expect(routes.pushes, 2);
      expect(find.byType(SearchPage), findsOneWidget);
      open();
      await t.pumpAndSettle();
      expect(routes.pushes, 2);
      await t.pageBack();
      await t.pumpAndSettle();
      final again = t
          .widget<DiscoveryPage>(find.byType(DiscoveryPage))
          .onSearch;
      again();
      await t.pumpAndSettle();
      expect(routes.pushes, 3);
      await t.pumpWidget(const SizedBox());
    },
  );
}

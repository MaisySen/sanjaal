// 0.5.18 defect batch: nav labels render, Me reaches Notifications, settings
// icons are distinct, sign-out asks first.
// Synthetic fixtures only.
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/glass_nav.dart';
import 'package:sanjaal/main.dart' show buildTheme;
import 'package:sanjaal/notifications_page.dart';
import 'package:sanjaal/ph.dart';
import 'package:sanjaal/profile_pages.dart' show MePage;
import 'package:sanjaal/settings_page.dart';

import 'upload_center_test.dart' as h;

void main() {
  setUpAll(() async {
    for (final p in [
      ('Roboto', '${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf'),
      ('NotoDev', 'assets/fonts/NotoSansDevanagari.ttf'),
      ('MaterialIcons', '${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),
    ]) {
      final f = File(p.$2);
      if (f.existsSync()) {
        final l = FontLoader(p.$1)..addFont(Future.value(ByteData.sublistView(Uint8List.fromList(f.readAsBytesSync()))));
        await l.load();
      }
    }
  });

  Widget wrap(Widget child) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light, fontFamily: 'Roboto', fontFamilyFallback: const ['NotoDev']),
        home: child,
      );

  testWidgets('nav bar labels the selected tab and keeps every tab named', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(wrap(Scaffold(
      bottomNavigationBar: GlassNavBar(
        items: [
          NavItem('Home', 'house', 'house-fill'),
          NavItem('Reels', 'play-circle', 'play-circle-fill'),
          NavItem('Chats', 'chat-circle', 'chat-circle-fill'),
          NavItem('Wallet', 'wallet', 'wallet-fill'),
          NavItem('Me', 'user-circle', 'user-circle-fill'),
        ],
        index: 0,
        onSelected: (_) {},
      ),
    )));
    await h.flush(t);
    // The v4 bar draws one word: the selected tab. Every other tab keeps its
    // accessible name and tooltip, which is what a screen reader announces.
    expect(find.text('Home'), findsOneWidget, reason: 'the selected tab keeps its visible label');
    for (final label in ['Reels', 'Chats', 'Wallet', 'Me']) {
      expect(find.text(label), findsNothing, reason: '$label is not the selected tab');
      expect(find.byTooltip(label), findsOneWidget, reason: '$label keeps its accessible name');
    }
  });

  testWidgets('nav bar stays compact without labels when collapsed', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(wrap(Scaffold(
      bottomNavigationBar: GlassNavBar(
        compact: true,
        items: [
          NavItem('Home', 'house', 'house-fill'),
          NavItem('Reels', 'play-circle', 'play-circle-fill'),
          NavItem('Chats', 'chat-circle', 'chat-circle-fill'),
          NavItem('Wallet', 'wallet', 'wallet-fill'),
          NavItem('Me', 'user-circle', 'user-circle-fill'),
        ],
        index: 0,
        onSelected: (_) {},
      ),
    )));
    await h.flush(t);
    expect(find.text('Home'), findsNothing);
  });

  testWidgets('Me header bell opens Notifications', (t) async {
    await h.fixture(t, (s, c) async {
      await t.pumpWidget(wrap(MePage(session: s)));
      await h.flush(t);
      expect(find.byType(NotificationsPage), findsNothing);
      await t.tap(find.byTooltip('Notifications'));
      await h.flush(t);
      expect(find.byType(NotificationsPage), findsOneWidget);
    });
  });

  testWidgets('Me bell shows the server unread count and clears it', (t) async {
    await h.fixture(t, (s, c) async {
      await t.pumpWidget(wrap(MePage(session: s)));
      await h.flush(t);
      expect(find.byType(Badge), findsNothing);
      s.notificationUnread.value = 3;
      await h.flush(t);
      expect(find.byType(Badge), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      await t.tap(find.byTooltip('Notifications'));
      await h.flush(t);
      expect(find.byType(NotificationsPage), findsOneWidget);
      expect(s.notificationUnread.value, 0);
    });
  });

  testWidgets('Settings uses a gear, and drafts and saved icons differ', (t) async {
    await h.fixture(t, (s, c) async {
      await t.pumpWidget(wrap(MePage(session: s)));
      await h.flush(t);
      final gear = find.byWidgetPredicate((w) => w is IconButton && w.icon is PhIcon && (w.icon as PhIcon).icon == 'gear');
      expect(gear, findsOneWidget);
      await t.tap(gear);
      await h.flush(t);
      PhIcon leadingOf(String title) {
        final tile = t.widget<ListTile>(find.widgetWithText(ListTile, title));
        return t.widget<PhIcon>(find.descendant(of: find.byWidget(tile.leading!), matching: find.byType(PhIcon)));
      }
      expect(leadingOf('Saved drafts').icon, 'note-pencil');
      expect(leadingOf('Saved').icon, 'bookmark-simple');
    });
  });

  testWidgets('sign out asks before logging out', (t) async {
    await h.fixture(t, (s, c) async {
      await t.pumpWidget(wrap(SettingsPage(session: s)));
      await h.flush(t);
      await t.enterText(find.byType(TextField), 'logout');
      await t.pump();
      await t.tap(find.text('Sign out'));
      await h.flush(t);
      // Dialog up, still signed in.
      expect(find.text('Sign out?'), findsOneWidget);
      expect(s.user, isNotNull);
      await t.tap(find.widgetWithText(TextButton, 'Cancel'));
      await h.flush(t);
      expect(s.user, isNotNull);
      await t.tap(find.text('Sign out'));
      await h.flush(t);
      await t.tap(find.widgetWithText(TextButton, 'Sign out'));
      await h.flush(t);
      expect(s.user, isNull);
      expect(t.takeException(), isNull);
    });
  });
}

import 'dart:io';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/glass/glass_surface.dart';
import 'package:sanjaal/glass_nav.dart';
import 'package:sanjaal/main.dart' show buildTheme;
void main() {
  setUpAll(() async {
    final f = FontLoader('Roboto')..addFont(File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf').readAsBytes().then((b) => ByteData.sublistView(b)));
    await f.load();
  });
  for (final cfg in [[320.0, 1.8, 12, 108.0], [393.0, 1.0, 12, 74.0], [393.0, 1.0, 0, 58.0], [320.0, 1.8, 0, 62.0]]) {
    testWidgets('matrix ${cfg[0]} ${cfg[1]} badge ${cfg[2]}', (t) async {
      t.view.physicalSize = Size(cfg[0], 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        theme: buildTheme(Brightness.light, fontFamily: 'Roboto'),
        builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(cfg[1])), child: w!),
        home: Scaffold(
          body: const SizedBox.expand(),
          bottomNavigationBar: GlassNavBar(items: [
            const NavItem('Home', 'house', 'house-fill'),
            const NavItem('Reels', 'play-circle', 'play-circle-fill'),
            NavItem('Chats', 'chat-circle', 'chat-circle-fill', badge: cfg[2].toInt()),
            const NavItem('Wallet', 'wallet', 'wallet-fill'),
            const NavItem('Me', 'user-circle', 'user-circle-fill'),
          ], index: 0, onSelected: (_) {}),
        ),
      ));
      await t.pumpAndSettle();
      final capsule = t.getRect(find.descendant(of: find.byType(GlassNavBar), matching: find.byType(GlassSurface)).first);
      var extra = '';
      if (cfg[2] > 0) {
        final b = t.getRect(find.byType(Badge));
        extra = ' badge=${b.width.toStringAsFixed(1)}x${b.height.toStringAsFixed(1)} rimTop=${(b.top - capsule.top).toStringAsFixed(1)} bottomInside=${(capsule.bottom - b.bottom).toStringAsFixed(1)}';
      }
      print('MATRIX ${cfg[0]}x844 scale=${cfg[1]} badge=${cfg[2]} capsule=${capsule.height.toStringAsFixed(1)} expected=${cfg[3]}$extra');
    });
  }
}

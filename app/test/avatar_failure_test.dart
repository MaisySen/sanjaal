// Offline failed avatar downloads. No real profile fetch or device evidence.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/main.dart' show buildTheme;
import 'package:sanjaal/ui.dart' show Avatar;

void main() {
  setUpAll(() async {
    Directory('test/renders').createSync(recursive: true);
    for (final font in [
      ('Roboto', '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf'),
      ('NotoDev', 'assets/fonts/NotoSansDevanagari.ttf'),
    ]) {
      await (FontLoader(font.$1)..addFont(Future.value(ByteData.sublistView(File(font.$2).readAsBytesSync())))).load();
    }
  });
  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('failed avatar preserves initials and page interaction ${brightness.name}', (t) async {
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      var taps = 0;
      final key = GlobalKey();
      Widget page(String? url) => RepaintBoundary(key: key, child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(brightness, fontFamily: 'Roboto', fontFamilyFallback: ['NotoDev']),
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.8)), child: child!),
        home: Scaffold(body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final name in ['asha', 'सुनिता', '']) ListTile(
            leading: Avatar(user: {'username': name, 'avatar_url': ?url}),
            title: Text(name), onTap: () => taps++,
          ),
        ]))),
      ));
      await t.pumpWidget(page('https://fixture.invalid/avatar.png'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      for (final letter in ['A', 'सु', '?']) {
        expect(find.text(letter), findsOneWidget);
      }
      await t.tap(find.byType(ListTile).first);
      expect(taps, 1);
      await t.runAsync(() async {
        final image = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 2);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('test/renders/avatar_failure_${brightness.name}.png').writeAsBytesSync(data!.buffer.asUint8List());
        image.dispose();
      });
      await t.pumpWidget(page(null)); await t.pumpAndSettle();
      expect(t.widget<CircleAvatar>(find.byType(CircleAvatar).first).foregroundImage, isNull);
      await t.pumpWidget(page('https://fixture.invalid/replacement.png')); await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox()); await t.pumpAndSettle();
    });
  }
}

// Android polish batch: glass tab bar over a real CC0 photograph. Fixture only.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/glass_nav.dart';
import 'package:sanjaal/main.dart' show buildTheme;

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    final file = File(f);
    if (file.existsSync()) l.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
  }
  await l.load();
}

void main() {
  setUpAll(() async {
    final dir = '${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts';
    await _font('Roboto', ['$dir/Roboto-Regular.ttf', '$dir/Roboto-Medium.ttf', '$dir/Roboto-Bold.ttf']);
  });
  for (final b in [Brightness.light, Brightness.dark]) {
    for (final photo in ['mountain_high.jpg', 'momo_jhol.jpg']) {
      testWidgets('nav ${b.name} $photo', (tester) async {
        tester.view.physicalSize = const Size(1080, 600);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final key = GlobalKey();
        await tester.runAsync(() async {});
        await tester.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(debugShowCheckedModeBanner: false, theme: buildTheme(b, fontFamily: 'Roboto'),
          home: Scaffold(extendBody: true, body: Image.memory(File('test/fixtures/photos/$photo').readAsBytesSync(), fit: BoxFit.cover, width: double.infinity, height: double.infinity),
            bottomNavigationBar: GlassNavBar(index: 0, onSelected: (_) {}, items: const [
              NavItem('Home', 'house', 'house-fill'), NavItem('Reels', 'play-circle', 'play-circle-fill'), NavItem('Chats', 'chat-circle', 'chat-circle-fill', badge: 3),
              NavItem('Wallet', 'wallet', 'wallet-fill'), NavItem('Me', 'user', 'user-fill')])))));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.runAsync(() async {
          final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1);
          final data = await img.toByteData(format: ui.ImageByteFormat.png);
          Directory('test/renders/polish').createSync(recursive: true);
          File('test/renders/polish/nav_${b.name}_${photo.split('_').first}.png').writeAsBytesSync(data!.buffer.asUint8List());
        });
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}

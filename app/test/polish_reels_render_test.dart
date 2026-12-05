// Android polish batch: reel overlay over a real CC0 photograph standing in for the video frame.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/reels_page.dart' show ReelItem;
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
    await _font('MaterialIcons', ['$dir/MaterialIcons-Regular.otf']);
  });
  testWidgets('reel overlay', (tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await http.runWithClient(() async {
      SharedPreferences.setMockInitialValues({'refresh_token': 'r'});
      final s = Session();
      await tester.runAsync(() => s.restore());
      final key = GlobalKey();
      final photo = MemoryImage(File('test/fixtures/photos/mountain_high.jpg').readAsBytesSync());
      await tester.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(debugShowCheckedModeBanner: false, theme: buildTheme(Brightness.dark, fontFamily: 'Roboto').copyWith(progressIndicatorTheme: const ProgressIndicatorThemeData(color: Color(0x00000000))),
        home: Scaffold(backgroundColor: Colors.black, body: Stack(fit: StackFit.expand, children: [
          Image(image: photo, fit: BoxFit.cover),
          ReelItem(session: s, playing: false, muted: true, onToggleMute: () {}, bottomInset: 24, reel: {
            'public_id': 'r1', 'kind': 'reel', 'body': 'Annapurna at first light. Worth every step of the climb. #nepal', 'likes_count': 1204, 'comments_count': 86,
            'author': {'public_id': 'asha', 'username': 'asha', 'name': 'Asha Gurung'}, 'media': [{'type': 'video', 'url': 'https://fixture.invalid/v.mp4'}], 'created_at': '2026-12-05T00:00:00Z'}),
        ])))));
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1);
        final data = await img.toByteData(format: ui.ImageByteFormat.png);
        Directory('test/renders/polish').createSync(recursive: true);
        File('test/renders/polish/reels_dark.png').writeAsBytesSync(data!.buffer.asUint8List());
      });
      await tester.pumpWidget(const SizedBox());
    }, () => MockClient((r) async {
      final p = r.url.path;
      if (p.endsWith('/oauth/token')) return http.Response('{"access_token":"x","expires_in":3600}', 200);
      if (p.endsWith('/auth/me')) return http.Response('{"user":{"public_id":"me","name":"Bidur","username":"bidur"}}', 200);
      return http.Response('{"data":[]}', 200);
    }));
  });
}

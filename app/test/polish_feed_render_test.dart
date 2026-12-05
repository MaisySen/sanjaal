// Android polish batch: feed post cards with real CC0 photographs. Fixture
// data only; a layout check, not a device capture.
import 'dart:convert';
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
import 'package:sanjaal/feed_page.dart' show PostCard, feedImageProvider;
import 'package:sanjaal/main.dart' show buildTheme;

http.Response _json(Object o) => http.Response(jsonEncode(o), 200);
Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    final file = File(f);
    if (file.existsSync()) l.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
  }
  await l.load();
}

Map<String, dynamic> _post(String id, String who, String name, String body, List<String> photos, {int likes = 0, int comments = 0, String loc = ''}) => {
      'public_id': id, 'kind': 'post', 'body': body, 'location': loc,
      'author': {'public_id': who, 'username': who, 'name': name},
      'media': [for (final p in photos) {'type': 'image', 'url': 'https://fixture.invalid/$p'}],
      'hashtags': [], 'likes_count': likes, 'comments_count': comments, 'created_at': '2026-12-05T00:00:00Z',
    };

void main() {
  const files = ['temple_bells.jpg', 'momo_jhol.jpg', 'mountain_high.jpg', 'pashupati.jpg'];
  setUpAll(() async {
    final dir = '${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts';
    await _font('Roboto', ['$dir/Roboto-Regular.ttf', '$dir/Roboto-Medium.ttf', '$dir/Roboto-Bold.ttf']);
    await _font('MaterialIcons', ['$dir/MaterialIcons-Regular.otf']);
    final bytes = {for (final p in files) p: File('test/fixtures/photos/$p').readAsBytesSync()};
    feedImageProvider = (url) => MemoryImage(bytes[Uri.parse(url).pathSegments.last] ?? bytes.values.first);
  });
  for (final b in [Brightness.light, Brightness.dark]) {
    testWidgets('feed cards ${b.name}', (tester) async {
      tester.view.physicalSize = const Size(1080, 2800);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await http.runWithClient(() async {
        SharedPreferences.setMockInitialValues({'refresh_token': 'r'});
        final s = Session();
        await tester.runAsync(() => s.restore());
        final key = GlobalKey();
        final posts = [
          _post('a', 'asha', 'Asha Gurung', 'Temple bells at Pashupati, early morning light.', ['temple_bells.jpg'], likes: 342, comments: 18, loc: 'Kathmandu'),
          _post('b', 'sunita', 'Sunita Rai', 'Sunday momo with jhol achar, finally got it right.', ['momo_jhol.jpg'], likes: 87, comments: 6),
        ];
        await tester.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(debugShowCheckedModeBanner: false, theme: buildTheme(b, fontFamily: 'Roboto'), home: Scaffold(appBar: AppBar(title: const Text('Home')), body: ListView(children: [for (final p in posts) PostCard(session: s, post: p, onRemoved: () {})])))));
        for (var i = 0; i < 8; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.runAsync(() async {
          final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1);
          final data = await img.toByteData(format: ui.ImageByteFormat.png);
          Directory('test/renders/polish').createSync(recursive: true);
          File('test/renders/polish/feed_${b.name}.png').writeAsBytesSync(data!.buffer.asUint8List());
        });
        await tester.pumpWidget(const SizedBox());
      }, () => MockClient((r) async {
        final p = r.url.path;
        if (p.endsWith('/oauth/token')) return _json({'access_token': 'x', 'expires_in': 3600});
        if (p.endsWith('/auth/me')) return _json({'user': {'public_id': 'me', 'name': 'Bidur Khatri', 'username': 'bidur'}});
        return _json({'data': [], 'next_cursor': null});
      }));
    });
  }
}

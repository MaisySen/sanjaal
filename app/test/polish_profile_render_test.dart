// Android polish batch: own-profile header with a real photo grid. Fixture
// data and committed photographs only, layout check, not a device capture.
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
import 'package:sanjaal/feed_page.dart' show feedImageProvider;
import 'package:sanjaal/main.dart' show buildTheme;
import 'package:sanjaal/profile_pages.dart' show MePage;

http.Response _json(Object o) => http.Response(jsonEncode(o), 200);
Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    final file = File(f);
    if (file.existsSync()) l.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
  }
  await l.load();
}

void main() {
  final photos = ['mountain_high.jpg', 'temple_bells.jpg', 'momo_jhol.jpg', 'pashupati.jpg', 'momo_beef.jpg', 'lakeside_sunset.jpg'];
  setUpAll(() async {
    final dir = '${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts';
    await _font('Roboto', ['$dir/Roboto-Regular.ttf', '$dir/Roboto-Medium.ttf', '$dir/Roboto-Bold.ttf']);
    await _font('MaterialIcons', ['$dir/MaterialIcons-Regular.otf']);
    final bytes = {for (final p in photos.toSet()) p: File('test/fixtures/photos/$p').readAsBytesSync()};
    feedImageProvider = (url) {
      final name = Uri.parse(url).pathSegments.last;
      return MemoryImage(bytes[name] ?? bytes.values.first);
    };
  });
  for (final b in [Brightness.light, Brightness.dark]) {
    testWidgets('own profile with photos ${b.name}', (tester) async {
      tester.view.physicalSize = const Size(1080, 2160);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await http.runWithClient(() async {
        SharedPreferences.setMockInitialValues({'refresh_token': 'r'});
        final s = Session();
        await tester.runAsync(() => s.restore());
        final key = GlobalKey();
        await tester.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(debugShowCheckedModeBanner: false, theme: buildTheme(b, fontFamily: 'Roboto'), home: MePage(session: s))));
        for (var i = 0; i < 8; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.text('Bidur Khatri'), findsOneWidget);
        await tester.runAsync(() async {
          final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1);
          final data = await img.toByteData(format: ui.ImageByteFormat.png);
          Directory('test/renders/polish').createSync(recursive: true);
          File('test/renders/polish/profile_${b.name}.png').writeAsBytesSync(data!.buffer.asUint8List());
        });
        await tester.pumpWidget(const SizedBox());
      }, () => MockClient((r) async {
        final p = r.url.path;
        if (p.endsWith('/oauth/token')) return _json({'access_token': 'x', 'expires_in': 3600});
        if (p.endsWith('/auth/me')) return _json({'user': {'public_id': 'me', 'name': 'Bidur Khatri', 'username': 'bidur'}});
        if (p.endsWith('/notifications/unread-count')) return _json({'unread_count': 3});
        if (p.contains('/users/')) return _json({'user': {'public_id': 'me', 'name': 'Bidur Khatri', 'username': 'bidur', 'bio': 'Community, music and everyday moments.', 'location': 'Sydney', 'avatar_url': null, 'posts_count': 6, 'followers_count': 1284, 'following_count': 362, 'is_me': true}});
        if (p.endsWith('/posts')) {
          return _json({'data': [for (var i = 0; i < photos.length; i++) {'public_id': 'p$i', 'kind': 'post', 'body': '', 'author': {'public_id': 'me', 'username': 'bidur'}, 'media': [{'type': 'image', 'url': 'https://fixture.invalid/${photos[i]}'}], 'hashtags': [], 'created_at': '2026-11-17T06:00:00Z'}], 'next_cursor': null});
        }
        return _json({'data': [], 'next_cursor': null});
      }));
    });
  }
}

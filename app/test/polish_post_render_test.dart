// Android polish batch: post detail and the comments sheet at normal and
// large text, light and dark, with real CC0 photographs. Fixture data only;
// a layout check, not a device capture.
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
import 'package:sanjaal/feed_page.dart' show CommentsSheet, feedImageProvider;
import 'package:sanjaal/main.dart' show buildTheme;
import 'package:sanjaal/post_page.dart';

http.Response _json(Object o) => http.Response(jsonEncode(o), 200);
Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    final file = File(f);
    if (file.existsSync()) l.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
  }
  await l.load();
}

Map<String, dynamic> _c(String id, String who, String name, String body, {String? parent, int mins = 20}) => {
      'public_id': id, 'body': body, 'parent_id': parent, 'created_at': DateTime.now().toUtc().subtract(Duration(minutes: mins)).toIso8601String(),
      'author': {'public_id': who, 'username': who, 'name': name, 'avatar_url': null},
    };

void main() {
  setUpAll(() async {
    final dir = '${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts';
    await _font('Roboto', ['$dir/Roboto-Regular.ttf', '$dir/Roboto-Medium.ttf', '$dir/Roboto-Bold.ttf']);
    await _font('MaterialIcons', ['$dir/MaterialIcons-Regular.otf']);
    final bytes = File('test/fixtures/photos/temple_bells.jpg').readAsBytesSync();
    feedImageProvider = (url) => MemoryImage(bytes);
  });

  for (final b in [Brightness.light, Brightness.dark]) {
    for (final scale in [1.0, 1.8]) {
      for (final screen in ['post', 'comments']) {
        final tag = '${screen}_${b.name}_${scale == 1.0 ? 'normal' : 'large'}';
        testWidgets('$tag lays out without overflow', (tester) async {
          tester.view.physicalSize = const Size(1080, 2200);
          tester.view.devicePixelRatio = 3;
          addTearDown(tester.view.reset);
          await http.runWithClient(() async {
            SharedPreferences.setMockInitialValues({'refresh_token': 'r'});
            final s = Session();
            await tester.runAsync(() => s.restore());
            final key = GlobalKey();
            final home = screen == 'post'
                ? PostPage(session: s, postId: 'fixture')
                : Scaffold(body: CommentsSheet(session: s, postId: 'fixture', postAuthorId: 'asha'));
            await tester.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildTheme(b, fontFamily: 'Roboto'),
              builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
              home: home)));
            for (var i = 0; i < 10; i++) {
              await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
              await tester.pump(const Duration(milliseconds: 100));
            }
            expect(tester.takeException(), isNull);
            await tester.runAsync(() async {
              final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1);
              final data = await img.toByteData(format: ui.ImageByteFormat.png);
              Directory('test/renders/polish').createSync(recursive: true);
              File('test/renders/polish/$tag.png').writeAsBytesSync(data!.buffer.asUint8List());
            });
            await tester.pumpWidget(const SizedBox());
          }, () => MockClient((r) async {
            final p = r.url.path;
            if (p.endsWith('/oauth/token')) return _json({'access_token': 'x', 'expires_in': 3600});
            if (p.endsWith('/auth/me')) return _json({'user': {'public_id': 'me', 'name': 'Bidur Khatri', 'username': 'bidur'}});
            if (p.endsWith('/posts/fixture/comments')) {
              return _json({'can_comment': true, 'next_cursor': null, 'data': [
                _c('c1', 'sunita', 'Sunita Rai', 'Those bells at sunrise. Where exactly is this?', mins: 45),
                _c('c2', 'asha', 'Asha Gurung', 'Behind the main temple, near the river steps.', parent: 'c1', mins: 30),
                _c('c3', 'bikash', 'Bikash Thapa', 'Beautiful light. Saving this for the weekend walk with the whole family, thank you for sharing.', mins: 12),
                _c('c4', 'maya', 'Maya Shrestha', 'Same spot every morning, worth the early start.', mins: 3),
              ]});
            }
            if (p.endsWith('/posts/fixture')) {
              return _json({'post': {'public_id': 'fixture', 'kind': 'post', 'body': 'Temple bells at Pashupati, early morning light. Tea after the walk. Where should we meet next Saturday?', 'location': 'Kathmandu',
                'media': [{'type': 'image', 'url': 'https://fixture.invalid/temple_bells.jpg'}], 'hashtags': [],
                'author': {'public_id': 'asha', 'username': 'asha', 'name': 'Asha Gurung'}, 'likes_count': 342, 'comments_count': 4, 'created_at': DateTime.now().toUtc().subtract(const Duration(hours: 5)).toIso8601String()}});
            }
            return _json({'data': [], 'next_cursor': null});
          }));
        });
      }
    }
  }
}

// Android polish batch: story and post editors with a real photo at normal and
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
import 'package:sanjaal/main.dart' show buildTheme;
import 'package:cross_file/cross_file.dart';
import 'package:sanjaal/stories_page.dart' show StoryComposePage;
import 'package:sanjaal/creator_media_draft_store.dart' show CreatorMediaDraft;
import 'package:sanjaal/feed_page.dart' show ComposePage;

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
  });
  for (final b in [Brightness.light, Brightness.dark]) {
    for (final scale in [1.0, 1.8]) {
      for (final screen in ['story_editor', 'post_editor']) {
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
            final photo = XFile('test/fixtures/photos/temple_bells.jpg');
            final home = screen == 'story_editor'
                ? StoryComposePage(session: s, file: photo, isVideo: false)
                : ComposePage(session: s, savedMediaFiles: [photo], initialMediaDraft: CreatorMediaDraft('fixture', 'r1', 'Temple bells at Pashupati, early morning light.', false, false, ['temple_bells.jpg'], [1]));
            await tester.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildTheme(b, fontFamily: 'Roboto'),
              builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
              home: home)));
            for (var i = 0; i < 12; i++) {
              await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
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
            return _json({'data': [], 'next_cursor': null});
          }));
        });
      }
    }
  }
}

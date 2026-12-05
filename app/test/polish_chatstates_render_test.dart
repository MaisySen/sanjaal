// Android polish batch: chat with a photo message with real CC0 photographs. Fixture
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
import 'dart:async';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:sanjaal/api.dart' show apiBase;
import 'package:sanjaal/chat_pages.dart' show ChatPage;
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


class _Pick extends ImagePickerPlatform {
  _Pick(this.bytes);
  final List<int> bytes;
  @override
  Future<XFile?> getImageFromSource({required ImageSource source, ImagePickerOptions options = const ImagePickerOptions()}) async =>
      XFile.fromData(Uint8List.fromList(bytes), name: 'shot.jpg', mimeType: 'image/jpeg');
}

void main() {
  late Map<String, List<int>> bytes;
  setUpAll(() async {
    final dir = '${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts';
    await _font('Roboto', ['$dir/Roboto-Regular.ttf', '$dir/Roboto-Medium.ttf', '$dir/Roboto-Bold.ttf']);
    await _font('MaterialIcons', ['$dir/MaterialIcons-Regular.otf']);
    bytes = {for (final p in ['temple_bells.jpg', 'momo_jhol.jpg']) p: File('test/fixtures/photos/$p').readAsBytesSync()};
  });
  Map<String, dynamic> m(int seq, String who, String body, int mins, {String kind = 'text', String? media}) => {
        'public_id': 'm$seq', 'seq': seq, 'kind': kind, 'body': body, if (media != null) 'media_url': '$apiBase/conversations/c1/messages/m$seq/media',
        'sender': {'public_id': who, 'username': who == 'me' ? 'bidur' : 'asha'},
        'created_at': DateTime.now().subtract(Duration(minutes: mins)).toUtc().toIso8601String(),
      };
  for (final sc in ['typing', 'sending', 'failed', 'photofail']) for (final b in [Brightness.light, Brightness.dark]) {
    testWidgets('chat state $sc ${b.name}', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await http.runWithClient(() async {
        SharedPreferences.setMockInitialValues({'refresh_token': 'r'});
        final s = Session();
        await tester.runAsync(() => s.restore());
        final key = GlobalKey();
        await tester.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(debugShowCheckedModeBanner: false, theme: buildTheme(b, fontFamily: 'Roboto'),
          home: ChatPage(session: s, convo: const {'public_id': 'c1', 'type': 'direct', 'title': 'Asha Gurung'}))));
        Future<void> settle([int n = 8]) async {
          for (var i = 0; i < n; i++) {
            await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
            await tester.pump(const Duration(milliseconds: 100));
          }
        }
        await settle(10);
        if (sc == 'typing') {
          await tester.enterText(find.byType(TextField).last, 'Send me the spot pin, I will bring sel roti');
          await settle(3);
        } else if (sc == 'sending' || sc == 'photofail') {
          ImagePickerPlatform.instance = _Pick(File('test/fixtures/photos/mountain_high.jpg').readAsBytesSync());
          await tester.tap(find.byTooltip('Attach photo'));
          await settle(10);
          if (sc == 'photofail') { await tester.pump(const Duration(seconds: 7)); await settle(3); }
        } else {
          await tester.enterText(find.byType(TextField).last, 'Leaving now, see you at the temple gate');
          await settle(2);
          await tester.tap(find.byTooltip('Send message'));
          await settle(10);
        }
        await tester.runAsync(() async {
          final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1);
          final data = await img.toByteData(format: ui.ImageByteFormat.png);
          Directory('test/renders/polish').createSync(recursive: true);
          File('test/renders/polish/chatstate_${sc}_${b.name}.png').writeAsBytesSync(data!.buffer.asUint8List());
        });
        if (sc == 'sending') { await tester.pump(const Duration(seconds: 100)); }
        await tester.pumpWidget(const SizedBox());
      }, () => MockClient((r) async {
        final p = r.url.path;
        if (p.endsWith('/oauth/token')) return _json({'access_token': 'x', 'expires_in': 3600});
        if (p.endsWith('/auth/me')) return _json({'user': {'public_id': 'me', 'name': 'Bidur Khatri', 'username': 'bidur'}});
        if (p.endsWith('/m3/media')) return http.Response.bytes(bytes['temple_bells.jpg']!, 200);
        if (p.endsWith('/m5/media')) return http.Response.bytes(bytes['momo_jhol.jpg']!, 200);
        if (p.endsWith('/messages') && r.method == 'POST') {
          if (sc == 'sending') { await Completer<void>().future; }
          return http.Response('{"message":"No connection"}', 503, headers: {'content-type': 'application/json'});
        }
        if (p.endsWith('/messages')) {
          return _json({'typing': [], 'data': [
            m(1, 'asha', 'Look what I found near Pashupati this morning', 30),
            m(3, 'asha', '', 29, kind: 'image', media: 'x'),
            m(2, 'me', 'Wow, the light is perfect. Lunch after?', 25),
            m(4, 'asha', 'Yes! Momo place near Boudha', 22),
            m(5, 'me', '', 20, kind: 'image', media: 'x'),
          ]});
        }
        return _json({'data': []});
      }));
    });
  }
}

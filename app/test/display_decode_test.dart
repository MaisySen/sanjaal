// Display-size decode regression: chat photo bubbles and story photos must
// decode near display size, not at the camera's full resolution. Synthetic;
// no live/device evidence.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/chat_pages.dart';
import 'package:sanjaal/main.dart' show buildTheme;
import 'package:sanjaal/private_media_image.dart';
import 'package:sanjaal/stories_page.dart';
import 'package:sanjaal/ui.dart' show prefs;
import 'package:shared_preferences/shared_preferences.dart';

http.Response json(Object b, [int status = 200]) => http.Response(jsonEncode(b), status, headers: {'content-type': 'application/json; charset=utf-8'});

void main() {
  test('storyDisplayProvider decodes near display size without a hook', () {
    final p = storyDisplayProvider('https://unrelated.invalid/story.png');
    expect(p, isA<ResizeImage>());
    final r = p as ResizeImage;
    expect(r.width, 1080);
    expect(r.height, isNull);
    expect(r.policy, ResizeImagePolicy.fit);
    expect(r.imageProvider, isA<NetworkImage>());
    expect((r.imageProvider as NetworkImage).url, 'https://unrelated.invalid/story.png');
  });

  test('storyDisplayProvider honors the test hook unchanged', () {
    final hook = MemoryImage(Uint8List.fromList(const [1, 2, 3]));
    storyImageProvider = (_) => hook;
    addTearDown(() => storyImageProvider = null);
    expect(storyDisplayProvider('https://unrelated.invalid/story.png'), same(hook));
  });

  testWidgets('chat photo bubble decodes at bubble size, viewer keeps the full-resolution provider', (t) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    prefs.lang = 'en';
    addTearDown(() => prefs.lang = 'en');
    const mediaUrl = '$apiBase/conversations/chat/messages/m1/media';
    final imageMsg = {
      'public_id': 'm1', 'seq': 1, 'body': '', 'kind': 'image', 'media_url': mediaUrl,
      'sender': {'public_id': 'asha', 'username': 'asha'}, 'created_at': '2026-11-17T00:00:00Z',
    };
    await http.runWithClient(() async {
      final s = Session();
      await s.login('fixture', 'not-a-password');
      await t.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light, fontFamily: 'Roboto'),
        home: ChatPage(session: s, convo: {'public_id': 'chat', 'type': 'direct', 'title': 'Asha'}),
      ));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await t.pump();
      final bubbles = t.widgetList<Image>(find.byType(Image)).where((w) => w.image is ResizeImage).toList();
      expect(bubbles, isNotEmpty, reason: 'the photo bubble decodes through ResizeImage');
      final r = bubbles.first.image as ResizeImage;
      expect(r.width, 660, reason: '220 logical px at a 3x device pixel ratio');
      expect(r.policy, ResizeImagePolicy.fit);
      expect(r.imageProvider, isA<PrivateMediaImage>(), reason: 'private auth boundary is unchanged');
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    }, () => MockClient((r) async {
      if (r.url.path.endsWith('/oauth/token')) return json({'access_token': 'fixture', 'expires_in': 3600});
      if (r.url.path.endsWith('/auth/me')) return json({'user': {'public_id': 'me', 'username': 'fixture'}});
      if (r.url.path.endsWith('/read') || r.url.path.endsWith('/typing')) return json({});
      if (r.url.path.endsWith('/media')) return json({'message': 'held'}, 503);
      return json({'data': [imageMsg]});
    }));
    expect(t.takeException(), isNull);
  });
}

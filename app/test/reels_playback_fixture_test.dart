// Offline playback-state fixtures only, not native playback/device evidence.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:sanjaal/main.dart' show buildTheme;
import 'package:sanjaal/reels_page.dart';

import 'story_session_test.dart' as fixture;
import 'reel_item_retry_test.dart' show ReelsFixture, flush;

class PositionVideo extends fixture.StoryVideo {
  Duration position = const Duration(seconds: 12);
  @override
  Future<Duration> getPosition(int id) async => position;
}

Map<String, dynamic> playbackReel({Map<String, dynamic>? audio}) => {
  'public_id': 'reel-playback',
  'author': {'public_id': 'asha', 'username': 'asha', 'name': 'Asha Gurung'},
  'body': 'Evening practice for the community concert',
  if (audio != null) 'audio': audio,
  'media': [
    {'type': 'video', 'url': 'https://fixture.invalid/playback.mp4'},
  ],
  'likes_count': 212,
  'comments_count': 14,
};

void main() {
  setUpAll(() async {
    for (final p in [
      ('Roboto', '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf'),
      ('NotoDev', 'assets/fonts/NotoSansDevanagari.ttf'),
    ]) {
      await (FontLoader(p.$1)..addFont(Future.value(ByteData.sublistView(File(p.$2).readAsBytesSync())))).load();
    }
  });

  Future<void> pumpReel(WidgetTester t, ReelsFixture s, Map<String, dynamic> reel) async {
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.dark, fontFamily: 'Roboto', fontFamilyFallback: ['NotoDev']),
      home: Scaffold(backgroundColor: Colors.black, body: ReelItem(session: s, reel: reel, playing: true, muted: false, onToggleMute: () {})),
    ));
    for (var i = 0; i < 8; i++) {
      await flush(t);
    }
  }

  testWidgets('playing reel shows scrub bar with timestamps and original-audio attribution', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final old = VideoPlayerPlatform.instance, video = PositionVideo();
    VideoPlayerPlatform.instance = video;
    addTearDown(() => VideoPlayerPlatform.instance = old);
    final s = ReelsFixture();
    await pumpReel(t, s, playbackReel());
    // Scrub bar with elapsed and total timestamps (duration 0:30 from the fixture decoder event).
    expect(find.text('0:12'), findsOneWidget, reason: 'elapsed timestamp renders from the playback position');
    expect(find.text('0:30'), findsOneWidget, reason: 'duration timestamp renders from the initialized event');
    expect(find.text('Original audio · asha'), findsOneWidget, reason: 'audio attribution falls back to the author');
    await t.pumpWidget(const SizedBox());
    await flush(t);
    expect(t.takeException(), isNull);
  });

  testWidgets('reel prefers the server audio credit when present', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final old = VideoPlayerPlatform.instance, video = PositionVideo();
    VideoPlayerPlatform.instance = video;
    addTearDown(() => VideoPlayerPlatform.instance = old);
    final s = ReelsFixture();
    await pumpReel(t, s, playbackReel(audio: {'title': 'Resham Firiri', 'artist': 'Traditional'}));
    expect(find.text('Resham Firiri · Traditional'), findsOneWidget);
    expect(find.textContaining('Original audio'), findsNothing);
    await t.pumpWidget(const SizedBox());
    await flush(t);
    expect(t.takeException(), isNull);
  });
}

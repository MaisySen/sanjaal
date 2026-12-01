// Offline held-decoder fixtures only, not native playback/device evidence.
import 'dart:io';
import 'package:flutter/services.dart';
import 'profile_journey_test.dart' as review;
import 'dart:io';
import 'package:flutter/services.dart';
import 'profile_journey_test.dart' as review;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/reels_page.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'reel_item_retry_test.dart' show ReelsFixture, reel, flush;
import 'story_session_test.dart' show StoryVideo;

void main() {
  setUpAll(() async {
    await (FontLoader('Roboto')..addFont(Future.value(ByteData.sublistView(File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf').readAsBytesSync())))).load();
  });
  setUpAll(() async {
    await (FontLoader('Roboto')..addFont(Future.value(ByteData.sublistView(File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf').readAsBytesSync())))).load();
  });
  late StoryVideo video;
  late VideoPlayerPlatform previous;
  setUp(() {
    previous = VideoPlayerPlatform.instance;
    video = StoryVideo()..delayed = true;
    VideoPlayerPlatform.instance = video;
  });
  tearDown(() => VideoPlayerPlatform.instance = previous);
  for (final pooled in [true, false]) {
    testWidgets('held initialization times out and retries without late audio pooled=$pooled', (t) async {
      t.view.physicalSize = const Size(320, 640);t.view.devicePixelRatio = 1;addTearDown(t.view.reset);
      final session = ReelsFixture();
      await t.pumpWidget(RepaintBoundary(key: const ValueKey('review'), child: MaterialApp(theme: ThemeData(fontFamily: 'Roboto'), builder:(c,w)=>MediaQuery(data:MediaQuery.of(c).copyWith(textScaler:const TextScaler.linear(1.8)),child:w!),home: pooled
        ? ReelsPage(session: session, active: true)
        : Scaffold(body: ReelItem(session: session, reel: reel(0), playing: true, muted: true, onToggleMute: () {})))));
      await flush(t);
      await t.pump(const Duration(seconds: 19));
      expect(find.text('Video could not load'), findsNothing);
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Video could not load'), findsOneWidget);
      if (pooled) await review.shot(t, 'reel-initialization-deadline');
      if (pooled) await review.shot(t, 'reel-initialization-deadline');
      video.initialize(0);
      await flush(t);
      expect(find.text('Video could not load'), findsOneWidget);
      expect(video.calls, isNot(contains('play:0')));
      final created = video.nextId;
      video.delayed = false;
      await t.tap(find.text('Try again').first);
      await flush(t);
      expect(video.nextId, created + 1);
      expect(video.calls, contains('dispose:0'));
      expect(video.playing[created], isTrue);
      expect(find.text('Video could not load'), findsNothing);
      expect(session.reads, pooled ? 1 : 0);
      await t.pumpWidget(const SizedBox());
      await flush(t);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('timed-out pooled player stays failed across detach and late completion', (t) async {
    final session = ReelsFixture();
    final player = ReelPlayback('https://fixture.invalid/held.mp4');
    final item = reel(0);
    Widget host(bool shown) => MaterialApp(home: Scaffold(body: shown
      ? ReelItem(session: session, reel: item, playback: player, playing: true, muted: true, onToggleMute: () {}, onRetry: () {})
      : const SizedBox()));
    await t.pumpWidget(host(true));await flush(t);
    await t.pump(const Duration(seconds: 20));
    expect(player.failed, isTrue);
    await t.pumpWidget(host(false));await t.pump();
    video.initialize(0);await flush(t);
    await t.pumpWidget(host(true));await flush(t);
    expect(find.text('Video could not load'), findsOneWidget);
    expect(video.calls, isNot(contains('play:0')));
    await t.pumpWidget(const SizedBox());player.dispose();await flush(t);
    expect(t.takeException(), isNull);
  });
  for (final retirement in [true, false]) {
    testWidgets('initialization deadline cleaned up after retirement=$retirement', (t) async {
      final session = ReelsFixture();
      await t.pumpWidget(MaterialApp(home: ReelsPage(session: session, active: true)));
      await flush(t);
      if (retirement) {session.retire();await t.pump();}
      else {await t.pumpWidget(const SizedBox());await t.pump();}
      await t.pump(const Duration(seconds: 25));
      video.initialize(0);await flush(t);
      expect(video.calls, isNot(contains('play:0')));
      await t.pumpWidget(const SizedBox());await flush(t);
      expect(t.takeException(), isNull);
    });
  }
}

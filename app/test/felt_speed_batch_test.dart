// 0.5.14 felt-speed batch: instant post-detail transitions from the feed
// snapshot, a doubled image-cache byte budget, and video poster placeholders.
import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/feed_page.dart';
import 'package:sanjaal/main.dart' show applyImageCacheBudget, buildTheme;
import 'package:sanjaal/post_page.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'story_session_test.dart' show StoryVideo, flush;
import 'upload_center_test.dart' as h;

void main() {
  testWidgets('image cache budget doubles the byte runway for long feeds', (t) async {
    applyImageCacheBudget();
    expect(PaintingBinding.instance.imageCache.maximumSizeBytes, 192 << 20);
    expect(PaintingBinding.instance.imageCache.maximumSize, 2000);
  });

  testWidgets('post detail from the feed renders the snapshot instantly and revalidates in the background', (t) async {
    final gate = Completer<http.Response>();
    var reads = 0;
    await h.fixture(t, (s, c) async {
      final snapshot = h.post('fixture');
      await t.pumpWidget(MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: PostPage(session: s, postId: 'fixture', initial: snapshot),
      ));
      await t.pump();
      expect(find.text('Confirmed fixture'), findsOneWidget, reason: 'the tapped copy renders before the refresh responds');
      expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'no spinner over the snapshot');
      expect(identical(t.widget<PostCard>(find.byType(PostCard)).post, snapshot), isTrue);
      gate.complete(h.json({'post': {...h.post('fixture'), 'body': 'Fresh copy'}}));
      await h.flush(t);
      expect(find.text('Fresh copy'), findsOneWidget, reason: 'revalidation replaces the snapshot');
      expect(reads, 1, reason: 'exactly one background refresh');
      expect(t.takeException(), isNull);
    }, respond: (r) async { reads++; return gate.future; });
  });

  testWidgets('post detail ignores a mismatched snapshot and waits for the server copy', (t) async {
    final gate = Completer<http.Response>();
    await h.fixture(t, (s, c) async {
      await t.pumpWidget(MaterialApp(
        home: PostPage(session: s, postId: 'fixture', initial: const {'public_id': 'other'}),
      ));
      await t.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget, reason: 'a mismatched snapshot never renders');
      gate.complete(h.json({'post': h.post('fixture')}));
      await h.flush(t);
      expect(find.text('Confirmed fixture'), findsOneWidget);
      expect(t.takeException(), isNull);
    }, respond: (r) async => gate.future);
  });

  testWidgets('post unavailable still wins over the snapshot after revalidation', (t) async {
    final gate = Completer<http.Response>();
    await h.fixture(t, (s, c) async {
      await t.pumpWidget(MaterialApp(
        home: PostPage(session: s, postId: 'fixture', initial: h.post('fixture')),
      ));
      await t.pump();
      expect(find.text('Confirmed fixture'), findsOneWidget);
      gate.complete(h.json({'message': 'Not found'}, 404));
      await h.flush(t);
      expect(find.text('Post unavailable'), findsOneWidget, reason: 'current server visibility decides the final state');
      expect(find.text('Confirmed fixture'), findsNothing);
      expect(t.takeException(), isNull);
    }, respond: (r) async => gate.future);
  });

  testWidgets('video tile shows its poster while the player initializes', (t) async {
    final old = VideoPlayerPlatform.instance;
    final video = StoryVideo()..delayed = true;
    VideoPlayerPlatform.instance = video;
    addTearDown(() => VideoPlayerPlatform.instance = old);
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: VideoTile(
      url: 'https://fixture.invalid/v.mp4',
      posterUrl: 'https://fixture.invalid/p.jpg',
    ))));
    await t.pump();
    expect(find.byType(Image), findsOneWidget, reason: 'poster occupies the slot before the first video frame');
    expect(find.byType(CircularProgressIndicator), findsOneWidget, reason: 'a small spinner marks loading over the poster');
    video.initialize(0);
    await flush(t);
    expect(find.byType(Image), findsNothing, reason: 'the player replaces the poster once ready');
    expect(t.takeException(), isNull);
  });

  testWidgets('video tile without a poster keeps the plain spinner', (t) async {
    final old = VideoPlayerPlatform.instance;
    final video = StoryVideo()..delayed = true;
    VideoPlayerPlatform.instance = video;
    addTearDown(() => VideoPlayerPlatform.instance = old);
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: VideoTile(url: 'https://fixture.invalid/v.mp4'))));
    await t.pump();
    expect(find.byType(Image), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}

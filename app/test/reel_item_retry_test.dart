import 'dart:io';
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:sanjaal/main.dart' show buildTheme;
import 'package:sanjaal/ui.dart' show prefs;

import 'profile_journey_test.dart' as review;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/reels_page.dart';
import 'package:sanjaal/ph.dart';
import 'package:sanjaal/media_visibility.dart' show mediaRoutes;
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'story_session_test.dart' as fixture;

class ReelsFixture extends Session {
  ReelsFixture() : super(unregisterPush: (_) async {}) {
    user = {'public_id': 'reader', 'username': 'reader'};
    loading = false;
  }
  int reads = 0;
  @override
  Future<dynamic> call(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    expect(method, 'GET');
    expect(path, '/posts');
    reads++;
    return {
      'data': [for (var i = 0; i < 3; i++) reel(i)],
      'next_cursor': null,
    };
  }

  void retire() {
    user = null;
    notifyListeners();
  }
}

Map<String, dynamic> reel(int id) => {
  'public_id': 'reel-$id',
  'author': {'public_id': 'author', 'username': 'author'},
  'body': 'Synthetic reel $id',
  'media': [
    {'type': 'video', 'url': 'https://fixture.invalid/$id.mp4'},
  ],
  'likes_count': 0,
  'comments_count': 0,
};
Future<void> flush(WidgetTester t) async {
  await t.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 20)),
  );
  await t.pump(const Duration(milliseconds: 200));
  await t.pump();
}

class HeldVolumeVideo extends fixture.StoryVideo {
 final pending=Completer<void>();bool hold=true;bool reject=false;
 @override Future<void> setVolume(int id,double volume)async{
   calls.add('volume:$id:$volume');
   if(hold && volume==0)await pending.future;
   if(reject && volume==0)throw PlatformException(code:'fixture-volume-error');
 }
}
void main() {
  setUpAll(() async {
    for (final pair in [
      (
        'Roboto',
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
      ),
      ('NotoDev', 'assets/fonts/NotoSansDevanagari.ttf'),
    ]) {
      final loader = FontLoader(pair.$1)
        ..addFont(
          Future.value(ByteData.sublistView(File(pair.$2).readAsBytesSync())),
        );
      await loader.load();
    }
  });
  late fixture.StoryVideo video;
  late VideoPlayerPlatform previous;
  setUp(() {
    previous = VideoPlayerPlatform.instance;
    video = fixture.StoryVideo();
    VideoPlayerPlatform.instance = video;
  });
  tearDown(() {
    VideoPlayerPlatform.instance = previous;
  });
  testWidgets('held mute toggle times out without reviving after late acknowledgement',(t)async{
    final held=HeldVolumeVideo()..hold=false;VideoPlayerPlatform.instance=held;
    final muted=ValueNotifier(false);addTearDown(muted.dispose);final s=ReelsFixture(),item=reel(0);
    await t.pumpWidget(MaterialApp(home:Scaffold(body:ValueListenableBuilder<bool>(valueListenable:muted,builder:(_,m,_)=>ReelItem(session:s,reel:item,playing:true,muted:m,onToggleMute:()=>muted.value=!muted.value)))));await flush(t);
    held.hold=true;muted.value=true;await flush(t);await t.pump(const Duration(seconds:6));await flush(t);
    expect(held.playing[0],isFalse);expect(find.text('Video could not load'),findsOneWidget);
    held.pending.complete();await flush(t);expect(held.playing[0],isFalse);expect(find.text('Video could not load'),findsOneWidget);
    await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
  });
  testWidgets('mute toggle failure stops playback and offers retry',(t)async{
    final held=HeldVolumeVideo()..hold=false;VideoPlayerPlatform.instance=held;
    t.view.physicalSize=const Size(320,640);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
    final muted=ValueNotifier(false);addTearDown(muted.dispose);final s=ReelsFixture(),item=reel(0);
    await t.pumpWidget(RepaintBoundary(key:const ValueKey('review'),child:MaterialApp(debugShowCheckedModeBanner:false,theme:buildTheme(Brightness.dark,fontFamily:'Roboto'),home:Scaffold(body:ValueListenableBuilder<bool>(valueListenable:muted,builder:(_,m,_)=>ReelItem(session:s,reel:item,playing:true,muted:m,onToggleMute:()=>muted.value=!muted.value))))));await flush(t);
    expect(held.playing[0],isTrue);held.reject=true;muted.value=true;await flush(t);
    expect(t.takeException(),isNull);expect(find.text('Video could not load'),findsOneWidget);expect(held.playing[0],isFalse);
    await review.shot(t,'reel-mute-toggle-error');held.reject=false;await t.tap(find.text('Try again'));await flush(t);expect(held.playing[1],isTrue);
    await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
  });
  for(final paused in [false,true]) {
  testWidgets('reel manual pause survives covered route paused=$paused',(t)async{
    final nav=GlobalKey<NavigatorState>();
    t.view.physicalSize=const Size(320,640);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
    await t.pumpWidget(RepaintBoundary(key:const ValueKey('review'),child:MaterialApp(debugShowCheckedModeBanner:false,theme:buildTheme(Brightness.dark,fontFamily:'Roboto'),navigatorKey:nav,navigatorObservers:[mediaRoutes],home:Scaffold(body:ReelItem(session:ReelsFixture(),reel:reel(0),playing:true,muted:false,onToggleMute:(){})))));await flush(t);
    if(paused){await t.tap(find.byType(VideoPlayer));await flush(t);expect(video.playing[0],isFalse);}
    nav.currentState!.push(MaterialPageRoute<void>(builder:(_)=>const Scaffold(body:Text('Read comments fixture'))));await t.pumpAndSettle();expect(video.playing[0],isFalse);
    nav.currentState!.pop();await t.pumpAndSettle();expect(video.playing[0],!paused);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);await flush(t);expect(video.playing[0],isFalse);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);await flush(t);expect(video.playing[0],!paused);
    if(paused){await review.shot(t,'reel-manual-return');await t.tap(find.byType(VideoPlayer));await flush(t);expect(video.playing[0],isTrue);}
    await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
  });}
  testWidgets('tap pause updates the reel play overlay and tap resume removes it',(t)async{
    t.view.physicalSize=const Size(320,640);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
    await t.pumpWidget(RepaintBoundary(key:const ValueKey('review'),child:MaterialApp(debugShowCheckedModeBanner:false,theme:buildTheme(Brightness.dark,fontFamily:'Roboto'),home:Scaffold(body:ReelItem(session:ReelsFixture(),reel:reel(0),playing:true,muted:false,onToggleMute:(){})))));await flush(t);
    Finder overlay()=>find.byWidgetPredicate((w)=>w is PhIcon && w.icon=='play-fill' && w.size==88);
    expect(video.playing[0],isTrue);expect(overlay(),findsNothing);
    await t.tap(find.byType(VideoPlayer));await flush(t);expect(video.playing[0],isFalse);expect(overlay(),findsOneWidget);
    await review.shot(t,'reel-paused-overlay');
    await t.tap(find.byType(VideoPlayer));await flush(t);expect(video.playing[0],isTrue);expect(overlay(),findsNothing);
    await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
  });
  testWidgets('muted reel waits for native volume before autoplay and ignores retired acknowledgement',(t)async{
    final held=HeldVolumeVideo();VideoPlayerPlatform.instance=held;
    final session=ReelsFixture();final item=reel(0);
    Widget host(bool shown)=>MaterialApp(home:Scaffold(body:shown?ReelItem(session:session,reel:item,playing:true,muted:true,onToggleMute:(){}):const SizedBox()));
    await t.pumpWidget(host(true));await flush(t);
    expect(held.calls,contains('volume:0:0.0'));expect(held.calls,isNot(contains('play:0')));
    await t.pumpWidget(host(false));await flush(t);held.pending.complete();await flush(t);
    expect(held.calls,isNot(contains('play:0')));expect(t.takeException(),isNull);
  });
  testWidgets('initial mute acknowledgement gates autoplay until it completes',(t)async{
    final held=HeldVolumeVideo();VideoPlayerPlatform.instance=held;
    await t.pumpWidget(MaterialApp(home:Scaffold(body:ReelItem(session:ReelsFixture(),reel:reel(0),playing:true,muted:true,onToggleMute:(){}))));await flush(t);
    expect(held.calls,isNot(contains('play:0')));held.pending.complete();await flush(t);expect(held.playing[0],isTrue);
    await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
  });
  testWidgets('native mute failure exposes recovery instead of autoplay',(t)async{
    final held=HeldVolumeVideo()..hold=false..reject=true;VideoPlayerPlatform.instance=held;
    t.view.physicalSize=const Size(320,640);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
    await t.pumpWidget(RepaintBoundary(key:const ValueKey('review'),child:MaterialApp(debugShowCheckedModeBanner:false,theme:buildTheme(Brightness.dark,fontFamily:'Roboto'),builder:(c,w)=>MediaQuery(data:MediaQuery.of(c).copyWith(textScaler:const TextScaler.linear(1.8)),child:w!),home:Scaffold(body:ReelItem(session:ReelsFixture(),reel:reel(0),playing:true,muted:true,onToggleMute:(){})))));await flush(t);
    expect(held.calls,isNot(contains('play:0')));expect(find.text('Video could not load'),findsOneWidget);expect(find.text('Try again'),findsOneWidget);
    await review.shot(t,'reel-volume-failure');
    held.reject=false;await t.tap(find.text('Try again'));await flush(t);expect(held.playing[1],isTrue);
    await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
  });
  for (final lang in ['en', 'ne']) {
    for (final mode in [Brightness.light, Brightness.dark]) {
      testWidgets('failed item retry large-text pixels $lang ${mode.name}', (
        t,
      ) async {
        t.view.physicalSize = const Size(320, 640);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        prefs.lang = lang;
        addTearDown(() => prefs.lang = 'en');
        final s = ReelsFixture();
        video.failNext = true;
        await t.pumpWidget(
          RepaintBoundary(
            key: const ValueKey('review'),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildTheme(
                mode,
                fontFamily: 'Roboto',
                fontFamilyFallback: ['NotoDev'],
              ),
              builder: (c, w) => MediaQuery(
                data: MediaQuery.of(c)
                    .copyWith(textScaler: TextScaler.linear(1.8)),
                child: w!,
              ),
              home: ReelsPage(session: s, active: true, bottomInset: 140),
            ),
          ),
        );
        await flush(t);
        await review.shot(t, 'reel-item-retry-$lang-${mode.name}');
        expect(t.takeException(), isNull);
        await t.tap(
          find
              .text(prefs.lang == 'en' ? 'Try again' : 'फेरि प्रयास गर्नुहोस्')
              .first,
        );
        await flush(t);
        expect(s.reads, 1);
        expect(video.nextId, 3);
        await t.pumpWidget(const SizedBox());
        await flush(t);
        expect(t.takeException(), isNull);
      });
    }
  }
  testWidgets(
    'item retry replaces only failed pooled player without refetch or page reset',
    (t) async {
      final session = ReelsFixture();
      video.failNext = true;
      await t.pumpWidget(
        MaterialApp(home: ReelsPage(session: session, active: true)),
      );
      await flush(t);
      expect(find.text('Video could not load'), findsOneWidget);
      expect(video.nextId, 2);
      expect(session.reads, 1);
      await t.tap(find.text('Try again').first);
      await flush(t);
      expect(find.text('Video could not load'), findsNothing);
      expect(video.nextId, 3);
      expect(session.reads, 1);
      expect(video.calls, contains('dispose:0'));
      expect(video.calls, isNot(contains('dispose:1')));
      expect(video.playing[2], isTrue);
      expect(t.widget<PageView>(find.byType(PageView)).controller!.page, 0);
      await t.pumpWidget(const SizedBox());
      await flush(t);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('runtime decoder error exposes the same bounded retry', (
    t,
  ) async {
    final session = ReelsFixture();
    await t.pumpWidget(
      MaterialApp(home: ReelsPage(session: session, active: true)),
    );
    await flush(t);
    video.streams[0]!.addError(
      PlatformException(
        code: 'VideoError',
        message: 'Synthetic runtime decoder error',
      ),
    );
    await flush(t);
    expect(find.text('Video could not load'), findsOneWidget);
    await t.tap(find.text('Try again').first);
    await flush(t);
    expect(video.nextId, 3);
    expect(session.reads, 1);
    expect(video.playing[2], isTrue);
    await t.pumpWidget(const SizedBox());
    await flush(t);
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'pool retry ignores healthy or pending replacements and preserves neighbours',
    (t) async {
      video.failNext = true;
      final pool = ReelPlayerPool();
      final list = [reel(0), reel(1), reel(2)];
      pool.warm(list, 1);
      await flush(t);
      final healthy = pool.forReel(list[1]);
      expect(pool.discardFailedFor(list[1]), isFalse);
      expect(pool.discardFailedFor(list[0]), isTrue);
      pool.warm(list, 1);
      expect(pool.discardFailedFor(list[0]), isFalse);
      await flush(t);
      expect(identical(healthy, pool.forReel(list[1])), isTrue);
      expect(pool.length, 3);
      expect(video.nextId, 4);
      expect(video.playing.values.any((x) => x), isFalse);
      pool.dispose();
      await flush(t);
    },
  );
  testWidgets('standalone item can retry once and respects inactive playback', (
    t,
  ) async {
    final session = ReelsFixture();
    video.failNext = true;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReelItem(
            session: session,
            reel: reel(0),
            playing: true,
            muted: true,
            onToggleMute: () {},
          ),
        ),
      ),
    );
    await flush(t);
    await t.tap(find.text('Try again'));
    await flush(t);
    expect(video.nextId, 2);
    expect(find.text('Video could not load'), findsNothing);
    expect(video.playing[1], isTrue);
    await t.pumpWidget(const SizedBox());
    await flush(t);
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'inactive tab cannot trigger retry and retired session cannot start late replacement',
    (t) async {
      final session = ReelsFixture();
      final active = ValueNotifier(true);
      video.failNext = true;
      await t.pumpWidget(
        MaterialApp(
          home: ValueListenableBuilder<bool>(
            valueListenable: active,
            builder: (_, value, _) =>
                ReelsPage(session: session, active: value),
          ),
        ),
      );
      await flush(t);
      active.value = false;
      await t.pump();
      expect(
        t
            .widget<TextButton>(
              find.widgetWithText(TextButton, 'Try again').first,
            )
            .onPressed,
        isNull,
      );
      expect(video.nextId, 2);
      active.value = true;
      await t.pump();
      video.delayed = true;
      await t.tap(find.text('Try again'));
      await flush(t);
      expect(video.nextId, 3);
      session.retire();
      await t.pump();
      video.initialize(2);
      await flush(t);
      expect(video.playing.values.any((x) => x), isFalse);
      expect(find.text('Try again'), findsNothing);
      expect(session.reads, 1);
      await t.pumpWidget(const SizedBox());
      await flush(t);
      active.dispose();
      expect(t.takeException(), isNull);
    },
  );
}

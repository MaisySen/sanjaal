// Real media widgets against a fake video platform. No codec, device, speaker,
// microphone, camera or live delivery is exercised.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/feed_page.dart';
import 'package:sanjaal/reels_page.dart';
import 'package:sanjaal/stories_page.dart';
import 'package:sanjaal/media_visibility.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

class _Video extends VideoPlayerPlatform {
  final streams = <int, StreamController<VideoEvent>>{};
  final playing = <int, bool>{};
  final calls = <String>[];
  var nextId = 0;
  bool delayed = false;
  bool failNext = false;
  @override
  Future<void> init() async {}
  void initialize(int id) => streams[id]!.add(VideoEvent(eventType: VideoEventType.initialized, size: const Size(100, 100), duration: const Duration(seconds: 30)));
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    final id = nextId++;
    streams[id] = StreamController<VideoEvent>();
    playing[id] = false;
    if (failNext) { failNext = false; streams[id]!.addError(PlatformException(code:'VideoError',message:'fixture decoder failure')); } else if (!delayed) { initialize(id); }
    return id;
  }
  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => streams[playerId]!.stream;
  @override
  Future<void> dispose(int playerId) async { calls.add('dispose:$playerId'); playing[playerId] = false; }
  @override
  Future<void> play(int playerId) async { calls.add('play:$playerId'); playing[playerId] = true; }
  @override
  Future<void> pause(int playerId) async { calls.add('pause:$playerId'); playing[playerId] = false; }
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {}
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}
  @override
  Future<void> setAllowBackgroundPlayback(bool allowBackgroundPlayback) async {}
  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;
  @override
  Future<void> seekTo(int playerId, Duration position) async {}
  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const ColoredBox(color: Colors.black);
}
Future<void> flush(WidgetTester t) async {
  await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
  await t.pump(const Duration(milliseconds: 400));
}
Widget app(Widget child, {GlobalKey<NavigatorState>? nav,ThemeData? theme}) => MaterialApp(theme:theme,navigatorKey: nav, navigatorObservers: [mediaRoutes], home: Scaffold(body: child));
Widget reel({bool active = true}) => ReelItem(session: Session()..user={'public_id':'fixture-owner','username':'fixture-owner'}, reel: {'public_id': 'reel', 'body': 'Fixture', 'media': [{'type': 'video', 'url': 'https://fixture.invalid/video.mp4'}], 'author': {'username': 'fixture'}}, playing: active, muted: false, onToggleMute: () {});
Widget story() => StoryViewer(session: Session()..user={'public_id':'fixture','username':'fixture'}, group: {'author': {'username': 'fixture'}, 'items': [{'public_id': 'story', 'type': 'video', 'url': 'https://fixture.invalid/story.mp4', 'created_at': '2026-11-16T14:00:00Z'}]});
void background(WidgetTester t) {
  for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
    t.binding.handleAppLifecycleStateChanged(state);
  }
}
void foreground(WidgetTester t) {
  for (final state in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
    t.binding.handleAppLifecycleStateChanged(state);
  }
}
void main() {Directory('test/renders/sanjaal-discovery-review').createSync(recursive:true);
  setUpAll(()async{
    final font=FontLoader('Roboto')..addFont(File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf').readAsBytes().then((b)=>ByteData.sublistView(b)));
    await font.load();
  });
  late _Video video;
  late VideoPlayerPlatform old;
  setUp(() { old = VideoPlayerPlatform.instance; video = _Video(); VideoPlayerPlatform.instance = video; });
  tearDown(() { VideoPlayerPlatform.instance = old; });

  for(final change in ['same member','other member','logout']) {
  testWidgets('retained Reels destination cannot follow or retain playback after $change',(t)async{
    SharedPreferences.setMockInitialValues({});var follows=0;String owner='me';final shot=GlobalKey();
    t.view.physicalSize=const Size(390,844);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
    await http.runWithClient(()async{
      final session=Session(unregisterPush:(_)async{});await session.login('fixture','not-a-password');
      await t.pumpWidget(app(RepaintBoundary(key:shot,child:ReelsPage(session:session,active:true)),theme:ThemeData(fontFamily:'Roboto')));await flush(t);await flush(t);
      expect(find.text('Old-session reel'),findsOneWidget);expect(video.playing.values.any((v)=>v),isTrue);
      if(change=='logout'){await session.logout();}else{if(change=='other member')owner='replacement';await session.login('fixture','not-a-password');}await flush(t);
      final follow=find.widgetWithText(OutlinedButton,'Follow');
      if(follow.evaluate().isNotEmpty){await t.tap(follow);await flush(t);}
      expect(follows,0,reason:'retained reel must not borrow replacement login for Follow');
      expect(find.text('Old-session reel'),findsNothing);expect(video.playing.values.every((v)=>!v),isTrue);expect(t.takeException(),isNull);
      if(change=='same member'){
        await t.runAsync(()async{final image=await (shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio:2);final bytes=await image.toByteData(format:ui.ImageByteFormat.png);File('test/renders/sanjaal-discovery-review/reels-session-retired.png').writeAsBytesSync(bytes!.buffer.asUint8List());image.dispose();});
      }
      await t.pumpWidget(const SizedBox());await flush(t);
    },()=>MockClient((r)async{
      if(r.url.path.endsWith('/oauth/token'))return http.Response(jsonEncode({'access_token':'fixture','expires_in':3600}),200);
      if(r.url.path.endsWith('/auth/me'))return http.Response(jsonEncode({'user':{'public_id':owner,'username':owner}}),200);
      if(r.url.path.endsWith('/follow')){follows++;return http.Response('{}',200);}
      return http.Response(jsonEncode({'data':[{'public_id':'old-reel','body':'Old-session reel','author':{'public_id':'other','username':'other'},'media':[{'type':'video','url':'https://fixture.invalid/old.mp4'}],'likes_count':0,'comments_count':0}],'next_cursor':null}),200);
    }));
  });
  }
  for(final outcome in ['success','failure']) {
    testWidgets('late reel follow $outcome cannot update old shared state after re-login',(t)async{
      SharedPreferences.setMockInitialValues({});final response=Completer<http.Response>();var writes=0;
      final item=<String,dynamic>{'public_id':'r','body':'Pending follow','author':{'public_id':'other','username':'other'},'media':[],'comments_count':0,'likes_count':0};
      await http.runWithClient(()async{
        final session=Session();await session.login('fixture','not-a-password');
        await t.pumpWidget(app(ReelItem(session:session,reel:item,playing:true,muted:false,onToggleMute:(){})));await flush(t);
        await t.tap(find.widgetWithText(OutlinedButton,'Follow'));await t.pump();expect(writes,1);
        await session.login('fixture','not-a-password');await flush(t);
        response.complete(http.Response(outcome=='success'?'{}':'{"message":"Late fixture failure"}',outcome=='success'?200:503));await flush(t);
        expect(find.text('Pending follow'),findsNothing);expect(find.textContaining('Late fixture failure'),findsNothing);expect(writes,1);expect(t.takeException(),isNull);await t.pumpWidget(const SizedBox());
      },()=>MockClient((r)async{
        if(r.url.path.endsWith('/oauth/token'))return http.Response(jsonEncode({'access_token':'fixture','expires_in':3600}),200);
        if(r.url.path.endsWith('/auth/me'))return http.Response(jsonEncode({'user':{'public_id':'me','username':'fixture'}}),200);
        writes++;return response.future;
      }));
    });
  }
  testWidgets('late reel page cannot restore content or initialize players after re-login',(t)async{
    SharedPreferences.setMockInitialValues({});final response=Completer<http.Response>();var reads=0;
    await http.runWithClient(()async{
      final session=Session();await session.login('fixture','not-a-password');
      await t.pumpWidget(app(ReelsPage(session:session,active:true)));await t.pump();expect(reads,1);
      await session.login('fixture','not-a-password');await t.pump();
      response.complete(http.Response(jsonEncode({'data':[{'public_id':'late','body':'Late old reel','author':{'public_id':'other','username':'other'},'media':[{'type':'video','url':'https://fixture.invalid/late.mp4'}]}],'next_cursor':null}),200));await flush(t);
      expect(find.textContaining('earlier sign-in'),findsOneWidget);expect(find.text('Late old reel'),findsNothing);expect(reads,1);expect(video.nextId,0);expect(t.takeException(),isNull);await t.pumpWidget(const SizedBox());
    },()=>MockClient((r)async{
      if(r.url.path.endsWith('/oauth/token'))return http.Response(jsonEncode({'access_token':'fixture','expires_in':3600}),200);
      if(r.url.path.endsWith('/auth/me'))return http.Response(jsonEncode({'user':{'public_id':'me','username':'fixture'}}),200);
      reads++;return response.future;
    }));
  });
  testWidgets('late reel initialization cannot start playback after session retirement',(t)async{
    SharedPreferences.setMockInitialValues({});video.delayed=true;
    await http.runWithClient(()async{
      final session=Session();await session.login('fixture','not-a-password');
      final item=<String,dynamic>{'public_id':'r','body':'Old pending player','author':{'public_id':'other','username':'other'},'media':[{'type':'video','url':'https://fixture.invalid/late.mp4'}]};
      await t.pumpWidget(app(ReelItem(session:session,reel:item,playing:true,muted:false,onToggleMute:(){})));await flush(t);expect(video.nextId,1);
      await session.login('fixture','not-a-password');await flush(t);video.initialize(0);await flush(t);
      expect(video.playing[0],isFalse);expect(video.calls,contains('dispose:0'));expect(find.text('Old pending player'),findsNothing);expect(t.takeException(),isNull);await t.pumpWidget(const SizedBox());
    },()=>MockClient((r)async=>http.Response(jsonEncode(r.url.path.endsWith('/oauth/token')?{'access_token':'fixture','expires_in':3600}:{'user':{'public_id':'me','username':'fixture'}}),200)));
  });

  testWidgets('return from retired reel comments performs no read with replacement login',(t)async{
    SharedPreferences.setMockInitialValues({});var reads=0;final nav=GlobalKey<NavigatorState>();
    await http.runWithClient(()async{
      final session=Session();await session.login('fixture','not-a-password');
      final item=<String,dynamic>{'public_id':'r','body':'Old comment owner','author':{'public_id':'other','username':'other'},'media':[],'comments_count':0};
      await t.pumpWidget(app(ReelItem(session:session,reel:item,playing:false,muted:false,onToggleMute:(){}),nav:nav));await flush(t);
      await t.tap(find.byTooltip('0'));await flush(t);expect(find.byType(CommentsSheet),findsOneWidget);expect(reads,1);
      await session.login('fixture','not-a-password');await flush(t);nav.currentState!.pop(1);await flush(t);
      expect(reads,1);expect(find.text('Old comment owner'),findsNothing);expect(t.takeException(),isNull);await t.pumpWidget(const SizedBox());
    },()=>MockClient((r)async{
      if(r.url.path.endsWith('/oauth/token'))return http.Response(jsonEncode({'access_token':'fixture','expires_in':3600}),200);
      if(r.url.path.endsWith('/auth/me'))return http.Response(jsonEncode({'user':{'public_id':'me','username':'fixture'}}),200);
      reads++;return http.Response(jsonEncode({'data':[],'next_cursor':null}),200);
    }));
  });
  testWidgets('accessible reel Refresh recovers a failed player at the same URL', (t) async {
    SharedPreferences.setMockInitialValues({});
    final s = Session(); var reads = 0;
    video.failNext = true;
    await http.runWithClient(() async {
      await s.login('fixture','fixture');
      await t.pumpWidget(app(ReelsPage(session:s,active:true))); await flush(t); await flush(t);
      expect(find.text('Video could not load'),findsOneWidget);
      final refresh = find.byTooltip('Refresh'); expect(refresh.hitTestable(),findsOneWidget);
      await t.tap(refresh); await flush(t); await flush(t);
      expect(reads,2); expect(video.nextId,2,reason:'failed decoder must be replaced, not reused');
      expect(find.text('Video could not load'),findsNothing);
      expect(video.calls,contains('dispose:0'));expect(video.playing[1],isTrue);
      expect(t.takeException(),isNull);await t.pumpWidget(const SizedBox());await flush(t);
    },()=>MockClient((r) async {
      if(r.url.path.endsWith('/oauth/token'))return http.Response(jsonEncode({'access_token':'fixture','expires_in':3600}),200);
      if(r.url.path.endsWith('/auth/me'))return http.Response(jsonEncode({'user':{'public_id':'me','username':'fixture'}}),200);
      reads++;
      return http.Response(jsonEncode({'data':[{'public_id':'r1','body':'Fixture','author':{'public_id':'other','username':'other'},'media':[{'type':'video','url':'https://fixture.invalid/same.mp4'}],'likes_count':0,'comments_count':0}],'next_cursor':null}),200);
    }));
  });
  testWidgets('deliberate recovery preserves healthy players and never starts inactive replacements', (t) async {
    final items=[for(var i=0;i<3;i++) <String,dynamic>{'public_id':'r$i','body':'Fixture','author':{'username':'fixture'},'media':[{'type':'video','url':'https://fixture.invalid/$i.mp4'}]}];
    final pool=ReelPlayerPool();video.failNext=true;pool.warm(items,1);await flush(t);
    final failed=pool.forReel(items[0])!;final healthy=pool.forReel(items[1])!;
    expect(failed.failed,isTrue);pool.discardFailed();pool.warm(items,1);await flush(t);
    expect(failed.disposed,isTrue);expect(identical(pool.forReel(items[1]),healthy),isTrue);
    expect(video.nextId,4);expect(pool.length,3);expect(video.playing.values.every((v)=>!v),isTrue);
    final replacement=pool.forReel(items[0])!;
    await t.pumpWidget(app(ReelItem(session:Session()..user={'public_id':'fixture-owner','username':'fixture-owner'},reel:items[0],playback:replacement,playing:false,muted:false,onToggleMute:(){})));await flush(t);
    expect(video.playing.values.every((v)=>!v),isTrue);
    pool.discardFailed();pool.warm(items,1);await flush(t);expect(video.nextId,4);
    await t.pumpWidget(const SizedBox());pool.dispose();await flush(t);expect(t.takeException(),isNull);
  });
  testWidgets('a retained ReelItem swaps pruned pooled ownership without replaying disposed controllers',(t)async{
    final pool=ReelPlayerPool();final session=Session()..user={'public_id':'fixture-owner','username':'fixture-owner'};
    final items=[for(var i=0;i<6;i++) <String,dynamic>{'public_id':'r$i','body':'Fixture','author':{'username':'fixture'},'media':[{'type':'video','url':'https://fixture.invalid/$i.mp4'}]}];
    Widget cell(Map<String,dynamic> item)=>app(ReelItem(key:const ValueKey('retained'),session:session,reel:item,playing:true,muted:false,onToggleMute:(){},playback:pool.forReel(item)));
    pool.warm(items,0);await t.pumpWidget(cell(items[0]));await flush(t);expect(video.playing[0],isTrue);
    pool.warm(items,4);await t.pumpWidget(cell(items[4]));await flush(t);expect(video.playing[0],isFalse);expect(video.playing.values.where((v)=>v).length,1);
    final cut=video.calls.length;pool.warm(items,0);await t.pumpWidget(cell(items[0]));await flush(t);
    expect(video.calls.skip(cut).where((v)=>v=='play:0'),isEmpty);expect(video.playing.values.where((v)=>v).length,1);expect(t.takeException(),isNull);
    await t.pumpWidget(const SizedBox());pool.dispose();await flush(t);expect(video.playing.values.every((v)=>!v),isTrue);
  });
  testWidgets('Reels pool retains previous/current/next without restarting a back swipe', (t) async {
    final pool=ReelPlayerPool();
    final items=[for(var i=0;i<6;i++) <String,dynamic>{'public_id':'r$i','media':[{'type':'video','url':'https://fixture.invalid/$i.mp4'}]}];
    pool.warm(items,1); await flush(t); expect(pool.length,3); expect(video.nextId,3);
    final previous=pool.forReel(items[1]);
    pool.warm(items,2); await flush(t); expect(pool.length,3); expect(video.nextId,4);
    expect(identical(pool.forReel(items[1]),previous),isTrue);
    pool.warm(items,1); await flush(t); expect(identical(pool.forReel(items[1]),previous),isTrue);
    expect(video.playing.values.every((p)=>!p),isTrue,reason:'preparation must never autoplay an adjacent reel');
    pool.dispose();await flush(t);expect(video.calls.where((c)=>c.startsWith('dispose:')).length,video.nextId);
  });
  testWidgets('Reels pool stops and discards players outside its three-item window', (t) async {
    final pool=ReelPlayerPool(); final items=[for(var i=0;i<6;i++) <String,dynamic>{'media':[{'type':'video','url':'https://fixture.invalid/$i.mp4'}]}];
    pool.warm(items,0);await flush(t);final old=pool.forReel(items[0])!;
    pool.warm(items,4);await flush(t);expect(old.disposed,isTrue);expect(pool.length,3);
    pool.warm(items,4);await flush(t);expect(video.nextId,5,reason:'repeated builds do not initialize players again');
    pool.dispose();await flush(t);
  });
  testWidgets('local story preview waits for play, pauses in background and stays paused on resume', (t) async {
    await t.pumpWidget(app(StoryComposePage(session: Session()..user={'public_id':'fixture-owner'}, file: XFile.fromData(Uint8List.fromList([1,2,3]), path: '/fixture.mp4', name: 'fixture.mp4'), isVideo: true)));
    await flush(t); expect(video.playing[0], isFalse);
    await t.tap(find.byTooltip('Play')); await flush(t); expect(video.playing[0], isTrue);
    background(t); await flush(t); expect(video.playing[0], isFalse);
    foreground(t); await flush(t); expect(video.playing[0], isFalse);
    await t.pumpWidget(const SizedBox()); await flush(t); expect(video.calls, contains('dispose:0')); expect(t.takeException(), isNull);
  });
  testWidgets('local story preview pauses when another route covers it', (t) async {
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(app(StoryComposePage(session: Session()..user={'public_id':'fixture-owner'}, file: XFile.fromData(Uint8List.fromList([1,2,3]), path: '/fixture.mp4', name: 'fixture.mp4'), isVideo: true), nav: nav));
    await flush(t); await t.tap(find.byTooltip('Play')); await flush(t); expect(video.playing[0], isTrue);
    nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('Cover'))));
    await flush(t); expect(video.playing[0], isFalse);
    nav.currentState!.pop(); await flush(t); expect(video.playing[0], isFalse);
    await t.pumpWidget(const SizedBox()); await flush(t); expect(t.takeException(), isNull);
  });
  for (final type in ['reel', 'feed']) {
    testWidgets('$type pauses under a pushed route and does not play while covered', (t) async {
      final nav = GlobalKey<NavigatorState>();
      await t.pumpWidget(app(type == 'reel' ? reel() : const VideoTile(url: 'https://fixture.invalid/feed.mp4'), nav: nav));
      await flush(t);
      if (type == 'feed') { await t.tap(find.byType(VideoTile)); await flush(t); }
      expect(video.playing[0], isTrue);
      nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('Cover'))));
      await flush(t);
      expect(video.playing[0], isFalse);
      nav.currentState!.pop();
      await flush(t);
      expect(video.playing[0], type == 'reel', reason: 'autoplay reel resumes, manually played feed stays paused');
      await t.pumpWidget(const SizedBox());
      await flush(t);
      expect(video.playing[0], isFalse);
      expect(t.takeException(), isNull);
    });
    testWidgets('$type stops when its tab ticker is hidden', (t) async {
      Future<void> show(bool enabled) async {
        await t.pumpWidget(app(TickerMode(enabled: enabled, child: type == 'reel' ? reel() : const VideoTile(url: 'https://fixture.invalid/feed.mp4'))));
        await flush(t);
      }
      await show(true);
      if (type == 'feed') { await t.tap(find.byType(VideoTile)); await flush(t); }
      expect(video.playing[0], isTrue);
      await show(false);
      expect(video.playing[0], isFalse);
      await t.pumpWidget(const SizedBox());
      await flush(t);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('late reel initialization does not autoplay under a covered route', (t) async {
    video.delayed = true;
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(app(reel(), nav: nav));
    await flush(t);
    nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('Cover'))));
    await flush(t);
    video.initialize(0);
    await flush(t);
    expect(video.calls, isNot(contains('play:0')));
    nav.currentState!.pop();
    await flush(t);
    expect(video.playing[0], isTrue);
    await t.pumpWidget(const SizedBox());
    await flush(t);
    expect(t.takeException(), isNull);
  });
  testWidgets('reel pauses in background and resumes only in foreground', (t) async {
    addTearDown(() => foreground(t));
    await t.pumpWidget(app(reel()));
    await flush(t);
    expect(video.playing[0], isTrue);
    background(t);
    await flush(t);
    expect(video.playing[0], isFalse);
    foreground(t);
    await flush(t);
    expect(video.playing[0], isTrue);
    await t.pumpWidget(const SizedBox());
    await flush(t);
    expect(t.takeException(), isNull);
  });
  testWidgets('story timer and video stop under another route and background', (t) async {
    addTearDown(() => foreground(t));
    await http.runWithClient(() async {
      final nav = GlobalKey<NavigatorState>();
      await t.pumpWidget(app(story(), nav: nav));
      await flush(t);
      expect(video.playing[0], isTrue);
      nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('Cover'))));
      await flush(t);
      expect(video.playing[0], isFalse);
      await t.pump(const Duration(seconds: 31));
      expect(find.text('Cover'), findsOneWidget);
      nav.currentState!.pop();
      await flush(t);
      expect(find.byType(StoryViewer), findsOneWidget);
      expect(video.playing[0], isTrue);
      background(t);
      await flush(t);
      expect(video.playing[0], isFalse);
      await t.pumpWidget(const SizedBox());
      await flush(t);
      expect(t.takeException(), isNull);
    }, () => MockClient((_) async => http.Response(jsonEncode({}), 200)));
  });
  testWidgets('story long press pauses actual controller and release resumes', (t) async {
    await http.runWithClient(() async {
      await t.pumpWidget(app(story()));
      await flush(t);
      expect(video.playing[0], isTrue);
      final gesture = await t.startGesture(const Offset(400, 300));
      await t.pump(const Duration(milliseconds: 600));
      await flush(t);
      expect(video.playing[0], isFalse);
      await gesture.up();
      await flush(t);
      expect(video.playing[0], isTrue);
      await t.pumpWidget(const SizedBox());
      await flush(t);
      expect(t.takeException(), isNull);
    }, () => MockClient((_) async => http.Response('{}', 200)));
  });
  testWidgets('reel pauses beneath a modal sheet and resumes after dismissal', (t) async {
    await t.pumpWidget(app(reel()));
    await flush(t);
    expect(video.playing[0], isTrue);
    showModalBottomSheet<void>(context: t.element(find.byType(ReelItem)), builder: (_) => const SizedBox(height: 100));
    await flush(t);
    expect(video.playing[0], isFalse);
    Navigator.of(t.element(find.byType(ReelItem))).pop();
    await flush(t);
    expect(video.playing[0], isTrue);
    await t.pumpWidget(const SizedBox());
    await flush(t);
    expect(t.takeException(), isNull);
  });
  testWidgets('late story initialization after exit cannot start playback', (t) async {
    video.delayed = true;
    await http.runWithClient(() async {
      await t.pumpWidget(app(story()));
      await flush(t);
      await t.pumpWidget(const SizedBox());
      await flush(t);
      video.initialize(0);
      await flush(t);
      expect(video.calls, isNot(contains('play:0')));
      expect(video.calls, contains('dispose:0'));
      expect(t.takeException(), isNull);
    }, () => MockClient((_) async => http.Response('{}', 200)));
  });
}

// Offline decoder-position fixtures only, not buffering/codec/device proof.
import 'dart:io';
import 'dart:async';
import 'package:sanjaal/main.dart' show buildTheme;
import 'package:flutter/services.dart';
import 'profile_journey_test.dart' as review;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/stories_page.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'story_first_frame_test.dart' show StoryRead;
import 'story_manual_pause_test.dart' show ProgressVideo;
import 'story_session_test.dart' show flush;
class HeldPlayVideo extends ProgressVideo {
 final pending=Completer<void>();
 @override Future<void> play(int id)async{await super.play(id);if(id==0)await pending.future;}
}
void main(){
 setUpAll(()async{await (FontLoader('Roboto')..addFont(Future.value(ByteData.sublistView(File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf').readAsBytesSync())))).load();});
 for(final paused in [false,true]) {
 testWidgets('runtime story decoder error stops progress and offers recovery paused=$paused',(t)async{
  t.view.physicalSize=const Size(320,640);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
  final old=VideoPlayerPlatform.instance,video=ProgressVideo();VideoPlayerPlatform.instance=video;addTearDown(()=>VideoPlayerPlatform.instance=old);
  final s=StoryRead();final group={'author':{'public_id':'author','username':'author'},'items':[for(final i in [1,2]){'public_id':'video-$i','url':'https://fixture.invalid/$i.mp4','type':'video','caption':'Video $i','created_at':'2026-11-26T00:00:00Z'}]};
  await t.pumpWidget(RepaintBoundary(key:const ValueKey('review'),child:MaterialApp(debugShowCheckedModeBanner:false,theme:buildTheme(paused?Brightness.dark:Brightness.light,fontFamily:'Roboto'),builder:(c,w)=>MediaQuery(data:MediaQuery.of(c).copyWith(textScaler:const TextScaler.linear(1.8)),child:w!),home:StoryViewer(session:s,group:group))));await flush(t);
  if(paused){await t.tap(find.byTooltip('Pause story'));await flush(t);}
  video.streams[0]!.addError(PlatformException(code:'VideoError',message:'Fixture runtime decode failure'));await flush(t);
  expect(find.text('This story is unavailable. It may have expired or its audience changed.'),findsOneWidget);expect(find.text('Try again'),findsOneWidget);
  expect(video.calls,contains('dispose:0'));expect(video.playing[0],isFalse);
  await review.shot(t,'story-runtime-${paused?'dark':'light'}');
  await t.pump(const Duration(seconds:40));expect(find.text('Video 1'),findsOneWidget);expect(video.nextId,1);
  await t.tap(find.text('Try again'));await flush(t);expect(video.nextId,2);expect(video.playing[1],!paused);
  expect(find.text('This story is unavailable. It may have expired or its audience changed.'),findsNothing);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
 }
 testWidgets('runtime error while initial play is held retires after completion without reviving',(t)async{
  final old=VideoPlayerPlatform.instance,video=HeldPlayVideo();VideoPlayerPlatform.instance=video;addTearDown(()=>VideoPlayerPlatform.instance=old);
  final s=StoryRead();final group={'author':{'public_id':'author','username':'author'},'items':[{'public_id':'video','url':'https://fixture.invalid/1.mp4','type':'video','caption':'Video 1','created_at':'2026-11-26T00:00:00Z'}]};
  await t.pumpWidget(MaterialApp(home:StoryViewer(session:s,group:group)));await flush(t);
  video.streams[0]!.addError(PlatformException(code:'VideoError',message:'Fixture runtime decode failure'));await flush(t);
  expect(find.text('Try again'),findsOneWidget);
  video.pending.complete();await flush(t);expect(video.calls,contains('dispose:0'));expect(video.playing[0],isFalse);expect(find.text('Try again'),findsOneWidget);
  await t.pumpWidget(const SizedBox());await flush(t);await t.pump(const Duration(seconds:1));expect(t.takeException(),isNull);
 });
 testWidgets('held video initialization offers retry instead of permanent loading',(t)async{
  t.view.physicalSize=const Size(320,640);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
  final old=VideoPlayerPlatform.instance,video=ProgressVideo()..delayed=true;VideoPlayerPlatform.instance=video;addTearDown(()=>VideoPlayerPlatform.instance=old);
  final s=StoryRead();final group={'author':{'public_id':'author','username':'author'},'items':[{'public_id':'video','url':'https://fixture.invalid/1.mp4','type':'video','caption':'Video 1','created_at':'2026-11-26T00:00:00Z'}]};
  await t.pumpWidget(RepaintBoundary(key:const ValueKey('review'),child:MaterialApp(debugShowCheckedModeBanner:false,theme:buildTheme(Brightness.light,fontFamily:'Roboto'),builder:(c,w)=>MediaQuery(data:MediaQuery.of(c).copyWith(textScaler:const TextScaler.linear(1.8)),child:w!),home:StoryViewer(session:s,group:group))));await flush(t);
  await t.pump(const Duration(seconds:16));await flush(t);
  expect(find.text('Try again'),findsOneWidget);expect(find.byType(CircularProgressIndicator),findsNothing);expect(video.calls,contains('dispose:0'));
  await review.shot(t,'story-init-deadline');
  video.initialize(0);await flush(t);expect(video.calls,isNot(contains('play:0')));expect(find.text('Try again'),findsOneWidget);
  video.delayed=false;await t.tap(find.text('Try again'));await flush(t);expect(video.nextId,2);expect(video.playing[1],isTrue);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
 testWidgets('held initial story play offers retry and late completion cannot revive it',(t)async{
  t.view.physicalSize=const Size(320,640);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
  final old=VideoPlayerPlatform.instance,video=HeldPlayVideo();VideoPlayerPlatform.instance=video;addTearDown(()=>VideoPlayerPlatform.instance=old);
  final s=StoryRead();final group={'author':{'public_id':'author','username':'author'},'items':[{'public_id':'video','url':'https://fixture.invalid/1.mp4','type':'video','caption':'Video 1','created_at':'2026-11-26T00:00:00Z'}]};
  await t.pumpWidget(RepaintBoundary(key:const ValueKey('review'),child:MaterialApp(debugShowCheckedModeBanner:false,theme:buildTheme(Brightness.dark,fontFamily:'Roboto'),home:StoryViewer(session:s,group:group))));await flush(t);
  await t.pump(const Duration(seconds:16));await flush(t);expect(find.text('Try again'),findsOneWidget);expect(video.playing[0],isFalse);
  await review.shot(t,'story-play-deadline');
  await t.tap(find.text('Try again'));await flush(t);expect(video.nextId,2);expect(video.playing[1],isTrue);
  video.pending.complete();await flush(t);expect(video.calls,contains('dispose:0'));expect(video.playing[1],isTrue);expect(find.text('Try again'),findsNothing);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
 testWidgets('stalled decoder position cannot advance story on elapsed wall time',(t)async{
  t.view.physicalSize=const Size(320,640);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
  final old=VideoPlayerPlatform.instance,video=ProgressVideo();VideoPlayerPlatform.instance=video;addTearDown(()=>VideoPlayerPlatform.instance=old);
  final s=StoryRead();final group={'author':{'public_id':'author','username':'author'},'items':[for(final i in [1,2]){'public_id':'video-$i','url':'https://fixture.invalid/$i.mp4','type':'video','caption':'Video $i','created_at':'2026-11-26T00:00:00Z'}]};
  await t.pumpWidget(RepaintBoundary(key:const ValueKey('review'),child:MaterialApp(debugShowCheckedModeBanner:false,theme:ThemeData(fontFamily:'Roboto'),home:StoryViewer(session:s,group:group))));await flush(t);
  await t.pump(const Duration(seconds:40));await flush(t);
  expect(find.text('Video 1'),findsOneWidget);expect(video.nextId,1);
  expect(t.widgetList<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).first.value,0);
  video.position=const Duration(seconds:15);await t.pump(const Duration(seconds:1));await flush(t);
  expect(t.widgetList<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).first.value,closeTo(.5,.01));await review.shot(t,'story-video-half-progress');
  await t.pump(const Duration(seconds:40));await flush(t);expect(find.text('Video 1'),findsOneWidget);
  video.streams[0]!.add(VideoEvent(eventType:VideoEventType.completed));await flush(t);await flush(t);
  expect(find.text('Video 2'),findsOneWidget);expect(video.nextId,2);expect(video.calls,contains('dispose:0'));
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
}

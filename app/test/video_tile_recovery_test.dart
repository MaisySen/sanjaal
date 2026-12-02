// Offline decoder recovery, not device playback evidence.
import 'dart:io';
import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/feed_page.dart';
import 'package:sanjaal/main.dart' show buildTheme;
import 'package:sanjaal/ui.dart';
import 'package:sanjaal/media_visibility.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'story_session_test.dart' show StoryVideo,flush;
import 'profile_journey_test.dart' as review;
class CommandVideo extends StoryVideo {
 String? failing;
 Completer<void>? held;
 @override Future<void> play(int id) async {
  if(failing=='play')throw PlatformException(code:'FixturePlay');
  if(held!=null)await held!.future;
  await super.play(id);
 }
 @override Future<void> pause(int id) async {
  if(failing=='pause')throw PlatformException(code:'FixturePause');
  await super.pause(id);
 }
}
void main(){
 setUpAll(()async{for(final p in [('MaterialIcons','${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),('Roboto','${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf'),('NotoDev','assets/fonts/NotoSansDevanagari.ttf')]){await (FontLoader(p.$1)..addFont(Future.value(ByteData.sublistView(File(p.$2).readAsBytesSync())))).load();}});
 late StoryVideo video;late VideoPlayerPlatform old;
 setUp((){old=VideoPlayerPlatform.instance;video=StoryVideo();VideoPlayerPlatform.instance=video;});tearDown(()=>VideoPlayerPlatform.instance=old);
 for(final command in ['play','pause','timeout']) {
 testWidgets('native $command command failure retires post video and permits explicit retry',(t)async{
  final native=CommandVideo();video=native;VideoPlayerPlatform.instance=native;
  await t.pumpWidget(const MaterialApp(home:Scaffold(body:VideoTile(url:'https://fixture.invalid/command.mp4'))));await flush(t);
  if(command=='pause'){await t.tap(find.byType(VideoTile));await flush(t);expect(native.playing[0],isTrue);}
  if(command=='timeout'){native.held=Completer<void>();}else{native.failing=command;}
  await t.tap(find.byType(VideoTile));await flush(t);
  if(command=='timeout'){await t.pump(const Duration(seconds:6));await flush(t);}
  expect(find.text('Video could not load'),findsOneWidget);if(command!='timeout')expect(native.calls,contains('dispose:0'));
  native.failing=null;final held=native.held;native.held=null;
  await t.tap(find.text('Try again'));await flush(t);expect(native.nextId,2);expect(native.playing[1],isFalse);
  held?.complete();await flush(t);expect(native.calls,contains('dispose:0'));expect(native.playing[0],isFalse);expect(find.text('Video could not load'),findsNothing);
  await t.tap(find.byType(VideoTile));await flush(t);expect(native.playing[1],isTrue);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
 }
 testWidgets('late play failure cannot retire replacement post video',(t)async{
  final native=CommandVideo();video=native;VideoPlayerPlatform.instance=native;
  Widget app(String id)=>MaterialApp(home:Scaffold(body:VideoTile(url:'https://fixture.invalid/$id.mp4')));
  await t.pumpWidget(app('old'));await flush(t);final held=Completer<void>();native.held=held;
  await t.tap(find.byType(VideoTile));await flush(t);native.held=null;
  await t.pumpWidget(app('new'));await flush(t);held.completeError(PlatformException(code:'FixtureLatePlay'));await flush(t);
  expect(find.text('Video could not load'),findsNothing);expect(native.nextId,2);expect(native.playing[1],isFalse);
  await t.tap(find.byType(VideoTile));await flush(t);expect(native.playing[1],isTrue);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
 testWidgets('background pause does not lose pending play cleanup',(t)async{
  final native=CommandVideo();video=native;VideoPlayerPlatform.instance=native;
  await t.pumpWidget(MaterialApp(navigatorObservers:[mediaRoutes],home:const Scaffold(body:VideoTile(url:'https://fixture.invalid/held.mp4'))));await flush(t);
  final held=Completer<void>();native.held=held;await t.tap(find.byType(VideoTile));await flush(t);
  t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);await flush(t);
  await t.pumpWidget(const SizedBox());await flush(t);held.complete();await flush(t);
  expect(native.calls,contains('dispose:0'));expect(native.playing[0],isFalse);
  t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);await t.pump(const Duration(seconds:6));expect(t.takeException(),isNull);
 });
 for(final brightness in [Brightness.light,Brightness.dark]) {
 testWidgets('failed play command recovery readable ${brightness.name}',(t)async{
  final native=CommandVideo();video=native;VideoPlayerPlatform.instance=native;
  t.view.physicalSize=const Size(320,640);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
  await t.pumpWidget(RepaintBoundary(key:const ValueKey('review'),child:MaterialApp(debugShowCheckedModeBanner:false,theme:buildTheme(brightness,fontFamily:'Roboto'),builder:(c,w)=>MediaQuery(data:MediaQuery.of(c).copyWith(textScaler:const TextScaler.linear(1.8)),child:w!),home:const Scaffold(body:SingleChildScrollView(child:VideoTile(url:'https://fixture.invalid/play.mp4'))))));await flush(t);
  native.failing='play';await t.tap(find.byType(VideoTile));await flush(t);
  expect(find.text('Video could not load'),findsOneWidget);expect(find.text('Try again').hitTestable(),findsOneWidget);
  await review.shot(t,'video-command-${brightness.name}');
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
 }
 for(final lang in ['en','ne']){for(final brightness in [Brightness.light,Brightness.dark]){
 testWidgets('failed post video has readable retry and remains manual play $lang ${brightness.name}',(t)async{
  prefs.lang=lang;addTearDown(()=>prefs.lang='en');video.failNext=true;t.view.physicalSize=const Size(320,640);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
  await t.pumpWidget(RepaintBoundary(key:const ValueKey('review'),child:MaterialApp(debugShowCheckedModeBanner:false,theme:buildTheme(brightness,fontFamily:'Roboto',fontFamilyFallback:['NotoDev']),builder:(c,w)=>MediaQuery(data:MediaQuery.of(c).copyWith(textScaler:const TextScaler.linear(1.8)),child:w!),home:const Scaffold(body:SingleChildScrollView(child:VideoTile(url:'https://fixture.invalid/video.mp4'))))));await flush(t);
  expect(find.text(t_('Video could not load')),findsOneWidget);await review.shot(t,'video-tile-retry-$lang-${brightness.name}');
  await t.tap(find.text(t_('Try again')));await flush(t);expect(video.nextId,2);expect(video.calls,contains('dispose:0'));expect(video.playing[1],isFalse);
  await t.tap(find.byType(VideoTile));await flush(t);expect(video.playing[1],isTrue);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });}}
 testWidgets('held initialization times out and late old completion cannot replace retry',(t)async{
  video.delayed=true;await t.pumpWidget(const MaterialApp(home:Scaffold(body:VideoTile(url:'https://fixture.invalid/held.mp4'))));await flush(t);
  await t.pump(const Duration(seconds:21));await flush(t);expect(find.text('Video could not load'),findsOneWidget);expect(video.calls,contains('dispose:0'));
  video.delayed=false;await t.tap(find.text('Try again'));await flush(t);video.initialize(0);await flush(t);
  expect(video.nextId,2);expect(find.text('Video could not load'),findsNothing);expect(video.playing.values.any((p)=>p),isFalse);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
 testWidgets('source replacement retires old player and runtime error retries',(t)async{
  Widget app(String url)=>MaterialApp(home:Scaffold(body:VideoTile(url:url)));
  await t.pumpWidget(app('https://fixture.invalid/one.mp4'));await flush(t);await t.tap(find.byType(VideoTile));await flush(t);
  await t.pumpWidget(app('https://fixture.invalid/two.mp4'));await flush(t);expect(video.calls,contains('dispose:0'));expect(video.playing[1],isFalse);
  video.streams[1]!.addError(PlatformException(code:'VideoError',message:'Fixture runtime error'));await flush(t);expect(find.text('Video could not load'),findsOneWidget);
  await t.tap(find.text('Try again'));await flush(t);expect(video.nextId,3);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
}

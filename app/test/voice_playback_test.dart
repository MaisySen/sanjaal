// Actual VoiceBubble with fake decoder/speaker and controlled private downloads.
// These are lifecycle fixtures, not audio/codec/device evidence.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:sanjaal/main.dart' show buildTheme;
import 'package:sanjaal/ui.dart' show prefs, t_;
import 'package:audioplayers_platform_interface/audioplayers_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/media_visibility.dart';
import 'package:sanjaal/voice.dart';
class Audio extends AudioplayersPlatformInterface {
 final prepared=<String>{};bool requirePrepared=false;
 final events=<String,StreamController<AudioEvent>>{};final calls=<String>[];Completer<void>? prepare,seekPending,resumePending,pausePending;bool fail=false,seekFails=false;final seeks=<Duration>[];final positions=<String,int>{};final playing=<String,bool>{};
 @override Future<void> create(String id)async{events[id]=StreamController.broadcast();}
 @override Stream<AudioEvent> getEventStream(String id)=>events[id]!.stream;
 @override Future<void> setSourceBytes(String id,Uint8List bytes,{String? mimeType})async{calls.add('source');if(fail)throw StateError('Fixture decode failed');if(prepare!=null)await prepare!.future;prepared.add(id);events[id]!.add(const AudioEvent(eventType:AudioEventType.prepared,isPrepared:true));}
 @override Future<void> setSourceUrl(String id,String url,{bool? isLocal,String? mimeType})=>setSourceBytes(id,Uint8List(0));
 @override Future<void> seek(String id,Duration position)async{seeks.add(position);if(seekPending!=null)await seekPending!.future;if(seekFails)throw StateError('Fixture seek failed');positions[id]=position.inMilliseconds;events[id]!.add(const AudioEvent(eventType:AudioEventType.seekComplete));}
 @override Future<void> pause(String id)async{calls.add('pause');if(pausePending!=null)await pausePending!.future;playing[id]=false;}
 @override Future<void> resume(String id)async{if(requirePrepared&&!prepared.contains(id))throw StateError('Fixture source released');calls.add('resume');playing[id]=true;if(resumePending!=null)await resumePending!.future;}
 @override Future<void> release(String id)async{}
 @override Future<void> stop(String id)async{calls.add('stop');}
 @override Future<void> setReleaseMode(String id,ReleaseMode mode)async{}
 @override Future<void> dispose(String id)async{calls.add('dispose');playing[id]=false;}
 @override Future<int?> getCurrentPosition(String id)async=>positions[id]??0;
 @override Future<int?> getDuration(String id)async=>1000;
 @override dynamic noSuchMethod(Invocation i)=>super.noSuchMethod(i);
}
class GlobalAudio implements GlobalAudioplayersPlatformInterface {
 @override Future<void> init()async{}
 @override Stream<GlobalAudioEvent> getGlobalEventStream()=>const Stream.empty();
 @override dynamic noSuchMethod(Invocation i)=>super.noSuchMethod(i);
}
class Download extends Session {
 final pending=<Completer<Uint8List>>[];var reads=0;
 @override Future<Uint8List> fetchBytes(String url){reads++;return pending.isEmpty?Future.value(Uint8List.fromList([1,2,3])):pending.removeAt(0).future;}
}
Future<void> flush(WidgetTester t)async{await t.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:25)));await t.pump();await t.pump(const Duration(milliseconds:400));}
Widget app(Widget child,{GlobalKey<NavigatorState>? nav})=>MaterialApp(navigatorKey:nav,navigatorObservers:[mediaRoutes],home:Scaffold(body:child));
// Mirrors the chat tile width, padding, shrink-wrapped outer column and timestamp.
Widget voiceRow(Widget voice)=>MaterialApp(debugShowCheckedModeBanner:false,home:Scaffold(body:ListView(padding:const EdgeInsets.all(12),children:[Align(alignment:Alignment.centerLeft,child:Container(constraints:const BoxConstraints(maxWidth:240),padding:const EdgeInsets.symmetric(horizontal:12,vertical:8),decoration:BoxDecoration(color:Colors.grey.shade200,borderRadius:BorderRadius.circular(20)),child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[voice,const Text('Just now',style:TextStyle(fontSize:11))])))])));
void main(){
 setUpAll(()async{for(final x in [('Roboto','${Platform.environment['FLUTTER_ROOT']??''}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf'),('MaterialIcons','${Platform.environment['FLUTTER_ROOT']??''}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),('NotoDev','assets/fonts/NotoSansDevanagari.ttf')]){final loader=FontLoader(x.$1)..addFont(Future.value(ByteData.sublistView(File(x.$2).readAsBytesSync())));await loader.load();}});
 late Audio audio;late AudioplayersPlatformInterface prior;late GlobalAudioplayersPlatformInterface global;
 setUp((){audio=Audio();prior=AudioplayersPlatformInterface.instance;global=GlobalAudioplayersPlatformInterface.instance;AudioplayersPlatformInterface.instance=audio;GlobalAudioplayersPlatformInterface.instance=GlobalAudio();});
 tearDown((){AudioplayersPlatformInterface.instance=prior;GlobalAudioplayersPlatformInterface.instance=global;});
 testWidgets('voice completion beats a delayed resume acknowledgement',(t)async{
  audio.resumePending=Completer<void>();
  t.view.physicalSize=const Size(320,640);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
  await t.pumpWidget(RepaintBoundary(key:const ValueKey('voice-shot'),child:voiceRow(const VoiceBubble(url:'https://fixture.invalid/voice'))));await t.tap(find.byTooltip('Play voice message'));await flush(t);
  final id=audio.events.keys.single;audio.playing[id]=false;
  audio.events[id]!.add(const AudioEvent(eventType:AudioEventType.complete));await flush(t);
  final oldResume=audio.resumePending!;audio.resumePending=null;
  expect(find.byTooltip('Play voice message'),findsOneWidget);
  await t.tap(find.byTooltip('Play voice message'));await flush(t);
  oldResume.complete();await flush(t);
  expect(audio.playing[id],isTrue);expect(find.byTooltip('Pause voice message'),findsOneWidget);
  audio.playing[id]=false;audio.events[id]!.add(const AudioEvent(eventType:AudioEventType.complete));await flush(t);
  expect(find.byTooltip('Play voice message'),findsOneWidget);expect(find.byTooltip('Pause voice message'),findsNothing);
  await t.runAsync(()async{final im=await t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('voice-shot'))).toImage(pixelRatio:2);final data=await im.toByteData(format:ui.ImageByteFormat.png);File('test/renders/sanjaal-voice-completion-proof.png').writeAsBytesSync(data!.buffer.asUint8List());im.dispose();});
  await t.tap(find.byTooltip('Play voice message'));await flush(t);expect(audio.calls.where((x)=>x=='source').length,3);expect(find.byTooltip('Pause voice message'),findsOneWidget);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
 for(final phase in ['download','decoder','resume','pause']) {
 testWidgets('held voice $phase has a bounded UI retry',(t)async{
  final held=Completer<void>();final bytes=Completer<Uint8List>();final session=Download();
  if(phase=='download')session.pending.add(bytes);
  if(phase=='decoder')audio.prepare=held;
  if(phase=='resume')audio.resumePending=held;
  t.view.physicalSize=const Size(320,640);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
  await t.pumpWidget(RepaintBoundary(key:const ValueKey('voice-shot'),child:voiceRow(VoiceBubble(url:'https://fixture.invalid/voice',session:session))));
  await t.tap(find.byTooltip('Play voice message'));await flush(t);
  if(phase=='pause'){audio.pausePending=held;await t.tap(find.byTooltip('Pause voice message'));await flush(t);}
  final oldId=audio.events.keys.single;
  await t.pump(const Duration(seconds:21));await flush(t);
  expect(find.byTooltip('Loading voice message'),findsNothing);
  expect(find.byTooltip('Play voice message'),findsOneWidget);
  expect(find.text('Could not play this voice message.'),findsOneWidget);
  if(phase=='decoder')await t.runAsync(()async{final im=await t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('voice-shot'))).toImage(pixelRatio:2);final data=await im.toByteData(format:ui.ImageByteFormat.png);File('test/renders/sanjaal-voice-command-proof.png').writeAsBytesSync(data!.buffer.asUint8List());im.dispose();});
  audio.prepare=null;audio.resumePending=null;audio.pausePending=null;
  await t.tap(find.byTooltip('Play voice message'));await flush(t);
  expect(audio.events.length,2);final newId=audio.events.keys.last;
  expect(audio.playing[newId],isTrue);
  held.complete();bytes.complete(Uint8List.fromList([1,2]));await flush(t);
  expect(audio.playing[newId],isTrue);expect(find.byTooltip('Pause voice message'),findsOneWidget);
  expect(audio.playing[oldId],isNot(isTrue));
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
 }
 testWidgets('held native seek retires its pending preview and allows retry',(t)async{
  t.view.physicalSize=const Size(320,640);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
  await t.pumpWidget(RepaintBoundary(key:const ValueKey('voice-shot'),child:voiceRow(const VoiceBubble(url:'https://fixture.invalid/voice'))));await t.tap(find.byTooltip('Play voice message'));await flush(t);
  audio.events.values.single.add(const AudioEvent(eventType:AudioEventType.duration,duration:Duration(seconds:100)));await flush(t);
  final held=Completer<void>();audio.seekPending=held;
  t.widget<Slider>(find.byType(Slider)).onChangeEnd!(.8);await flush(t);expect(find.text('1:20 / 1:40'),findsOneWidget);
  await t.pump(const Duration(seconds:36));await flush(t);
  expect(find.byTooltip('Loading voice message'),findsNothing);expect(find.byTooltip('Play voice message'),findsOneWidget);
  expect(find.text('Could not move within this voice message.'),findsOneWidget);
  await t.runAsync(()async{final im=await t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('voice-shot'))).toImage(pixelRatio:2);final data=await im.toByteData(format:ui.ImageByteFormat.png);File('test/renders/sanjaal-voice-seek-proof.png').writeAsBytesSync(data!.buffer.asUint8List());im.dispose();});
  audio.seekPending=null;await t.tap(find.byTooltip('Play voice message'));await flush(t);
  final replacement=audio.events.keys.last;expect(audio.playing[replacement],isTrue);
  held.complete();await flush(t);expect(audio.playing[replacement],isTrue);expect(find.text('1:20 / 1:40'),findsNothing);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
 testWidgets('seek preview time follows the thumb and stays pending until native completion',(t)async{
  await t.pumpWidget(app(const VoiceBubble(url:'https://fixture.invalid/voice')));await t.tap(find.byTooltip('Play voice message'));await flush(t);
  audio.events.values.single.add(const AudioEvent(eventType:AudioEventType.duration,duration:Duration(seconds:100)));await flush(t);
  await t.tap(find.byTooltip('Pause voice message'));await flush(t);
  t.widget<Slider>(find.byType(Slider)).onChanged!(.75);await t.pump();
  expect(find.text('1:15 / 1:40'),findsOneWidget);expect(audio.seeks,isEmpty);
  audio.seekPending=Completer<void>();t.widget<Slider>(find.byType(Slider)).onChangeEnd!(.75);await flush(t);
  expect(find.text('1:15 / 1:40'),findsOneWidget);expect(t.widget<Slider>(find.byType(Slider)).value,.75);
  expect(t.widget<Slider>(find.byType(Slider)).onChanged,isNull);
  audio.seekPending!.complete();await flush(t);
  expect(find.text('1:15 / 1:40'),findsOneWidget);expect(find.byTooltip('Play voice message'),findsOneWidget);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
 testWidgets('failed seek discards preview and restores the confirmed position',(t)async{
  await t.pumpWidget(app(const VoiceBubble(url:'https://fixture.invalid/voice')));await t.tap(find.byTooltip('Play voice message'));await flush(t);
  audio.events.values.single.add(const AudioEvent(eventType:AudioEventType.duration,duration:Duration(seconds:100)));await flush(t);
  await t.tap(find.byTooltip('Pause voice message'));await flush(t);
  t.widget<Slider>(find.byType(Slider)).onChangeEnd!(.2);await flush(t);
  expect(find.text('0:20 / 1:40'),findsOneWidget);
  audio.seekFails=true;t.widget<Slider>(find.byType(Slider)).onChanged!(.8);await t.pump();
  expect(find.text('1:20 / 1:40'),findsOneWidget);
  t.widget<Slider>(find.byType(Slider)).onChangeEnd!(.8);await t.pump(const Duration(seconds:31));await flush(t);
  expect(find.text('0:20 / 1:40'),findsOneWidget);expect(t.widget<Slider>(find.byType(Slider)).value,.2);
  expect(find.text('Could not move within this voice message.'),findsOneWidget);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
 testWidgets('completed default-release voice loads its source again only on explicit replay',(t)async{
  audio.requirePrepared=true;final s=Download();await t.pumpWidget(app(VoiceBubble(url:'https://fixture.invalid/private',session:s)));
  await t.tap(find.byTooltip('Play voice message'));await flush(t);
  final id=audio.events.keys.single;
  audio.events[id]!.add(const AudioEvent(eventType:AudioEventType.duration,duration:Duration(seconds:100)));await flush(t);
  // Native ReleaseMode.release drops the source at completion.
  audio.prepared.remove(id);audio.playing[id]=false;
  audio.events[id]!.add(const AudioEvent(eventType:AudioEventType.complete));await flush(t);
  expect(find.byTooltip('Play voice message'),findsOneWidget);expect(s.reads,1);
  expect(find.text('0:00 / 1:40'),findsOneWidget);
  expect(t.widget<Slider>(find.byType(Slider)).onChanged,isNull);
  await t.tap(find.byTooltip('Play voice message'));await flush(t);
  expect(s.reads,2);expect(audio.calls.where((c)=>c=='source').length,2);
  expect(audio.calls.where((c)=>c=='resume').length,2);
  expect(find.byTooltip('Pause voice message'),findsOneWidget);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
 testWidgets('failed completed-message replay stays retryable without automatic download',(t)async{
  final s=Download();await t.pumpWidget(app(VoiceBubble(url:'https://fixture.invalid/private',session:s)));
  await t.tap(find.byTooltip('Play voice message'));await flush(t);
  audio.events.values.single.add(const AudioEvent(eventType:AudioEventType.complete));await flush(t);
  final failed=Completer<Uint8List>();s.pending.add(failed);
  await t.tap(find.byTooltip('Play voice message'));await flush(t);failed.completeError(StateError('Fixture replay fetch failed'));await flush(t);
  expect(find.text('Could not play this voice message.'),findsOneWidget);
  expect(find.byTooltip('Play voice message'),findsOneWidget);expect(s.reads,2);
  await t.tap(find.byTooltip('Play voice message'));await flush(t);
  expect(s.reads,3);expect(find.byTooltip('Pause voice message'),findsOneWidget);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
 testWidgets('decoder stream failure during preparation cannot revive a retired player',(t)async{
  final held=Completer<void>();audio.prepare=held;final s=Download();
  await t.pumpWidget(app(VoiceBubble(url:'https://fixture.invalid/private',session:s)));
  await t.tap(find.byTooltip('Play voice message'));await flush(t);
  audio.events.values.single.addError(StateError('Fixture held preparation failure'));await flush(t);
  expect(find.byTooltip('Play voice message'),findsOneWidget);
  audio.prepare=null;await t.tap(find.byTooltip('Play voice message'));await flush(t);
  expect(audio.calls.where((x)=>x=='resume').length,1);
  held.complete();await flush(t);
  expect(audio.calls.where((x)=>x=='resume').length,1);expect(s.reads,2);
  expect(find.byTooltip('Pause voice message'),findsOneWidget);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
 testWidgets('runtime decoder failure stops playback and explicit retry creates a fresh source',(t)async{
  final s=Download();await t.pumpWidget(app(VoiceBubble(url:'https://fixture.invalid/private',session:s)));
  await t.tap(find.byTooltip('Play voice message'));await flush(t);
  final failed=audio.events.values.single;
  failed.addError(StateError('Fixture runtime decoder failure'));await flush(t);
  expect(find.text('Could not play this voice message.'),findsOneWidget);
  expect(find.byTooltip('Play voice message'),findsOneWidget);
  expect(audio.playing.values.where((v)=>v),isEmpty);
  await t.tap(find.byTooltip('Play voice message'));await flush(t);
  expect(s.reads,2);expect(audio.events.length,2);
  expect(find.byTooltip('Pause voice message'),findsOneWidget);
  failed.add(const AudioEvent(eventType:AudioEventType.duration,duration:Duration(seconds:999)));
  failed.add(const AudioEvent(eventType:AudioEventType.complete));await flush(t);
  expect(find.byTooltip('Pause voice message'),findsOneWidget);expect(find.text('0:00 / 16:39'),findsNothing);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
 testWidgets('covered decoder failure stays quiet and next play reloads the source',(t)async{
  final nav=GlobalKey<NavigatorState>();final s=Download();
  await t.pumpWidget(app(VoiceBubble(url:'https://fixture.invalid/private',session:s),nav:nav));
  await t.tap(find.byTooltip('Play voice message'));await flush(t);
  nav.currentState!.push(MaterialPageRoute(builder:(_)=>const Scaffold(body:Text('Covered'))));await flush(t);
  audio.events.values.single.addError(StateError('Fixture covered failure'));await flush(t);
  expect(find.text('Could not play this voice message.'),findsNothing);
  nav.currentState!.pop();await flush(t);
  expect(find.byTooltip('Play voice message'),findsOneWidget);
  await t.tap(find.byTooltip('Play voice message'));await flush(t);
  expect(s.reads,2);expect(find.byTooltip('Pause voice message'),findsOneWidget);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
 testWidgets('paused start position label matches slider zero after playback handoff',(t)async{
  await t.pumpWidget(app(const Column(children:[VoiceBubble(key:ValueKey('first-position'),url:'https://fixture.invalid/first'),VoiceBubble(key:ValueKey('second-position'),url:'https://fixture.invalid/second')])));
  final first=find.byKey(const ValueKey('first-position')),second=find.byKey(const ValueKey('second-position'));
  await t.tap(find.descendant(of:first,matching:find.byType(IconButton)));await flush(t);
  audio.events.values.first.add(const AudioEvent(eventType:AudioEventType.duration,duration:Duration(seconds:100)));await flush(t);
  await t.tap(find.descendant(of:second,matching:find.byType(IconButton)));await flush(t);
  expect(find.descendant(of:first,matching:find.text('0:00 / 1:40')),findsOneWidget);
  expect(t.widget<Slider>(find.descendant(of:first,matching:find.byType(Slider))).value,0);
  expect(find.descendant(of:first,matching:find.byTooltip('Play voice message')),findsOneWidget);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
 for(final pending in [true,false]) {
 testWidgets('second explicit voice play pauses first and retires its download pending=$pending',(t)async{
  final first=Download(),second=Download(),bytes=Completer<Uint8List>();if(pending)first.pending.add(bytes);
  await t.pumpWidget(app(Column(children:[VoiceBubble(key:const ValueKey('first'),url:'https://fixture.invalid/first',session:first),VoiceBubble(key:const ValueKey('second'),url:'https://fixture.invalid/second',session:second)])));
  Finder button(String key)=>find.descendant(of:find.byKey(ValueKey(key)),matching:find.byType(IconButton));
  await t.tap(button('first'));await flush(t);expect(audio.playing.values.where((v)=>v).length,pending?0:1);
  await t.tap(button('second'));await flush(t);expect(audio.playing.values.where((v)=>v).length,1);
  if(pending){bytes.complete(Uint8List.fromList([1,2]));await flush(t);}
  expect(audio.playing.values.where((v)=>v).length,1);
  expect(find.descendant(of:find.byKey(const ValueKey('first')),matching:find.byTooltip('Play voice message')),findsOneWidget);
  await t.tap(button('first'));await flush(t);expect(audio.playing.values.where((v)=>v).length,1);
  expect(find.descendant(of:find.byKey(const ValueKey('second')),matching:find.byTooltip('Play voice message')),findsOneWidget);
  expect(first.reads,pending?2:1);expect(second.reads,1);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
 }
 for(final playing in [true,false]) {
 testWidgets('voice seek moves once without changing playback playing=$playing',(t)async{
  final s=Download();await t.pumpWidget(app(VoiceBubble(url:'https://fixture.invalid/private',session:s)));
  expect(t.widget<Slider>(find.byType(Slider)).onChanged,isNull);
  await t.tap(find.byTooltip('Play voice message'));await flush(t);
  audio.events.values.last.add(const AudioEvent(eventType:AudioEventType.duration,duration:Duration(seconds:100)));await flush(t);
  if(!playing){await t.tap(find.byTooltip('Pause voice message'));await flush(t);}
  final resumes=audio.calls.where((c)=>c=='resume').length;
  final slider=t.widget<Slider>(find.byType(Slider));slider.onChanged!(.75);await t.pump();
  expect(audio.seeks,isEmpty);t.widget<Slider>(find.byType(Slider)).onChangeEnd!(.75);await flush(t);
  expect(audio.seeks,[const Duration(seconds:75)]);expect(s.reads,1);
  expect(audio.calls.where((c)=>c=='resume').length,resumes);
  expect(find.byTooltip(playing?'Pause voice message':'Play voice message'),findsOneWidget);
  expect(t.widget<Slider>(find.byType(Slider)).value,.75);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
 }
 testWidgets('actual slider gesture seeks once and covered callback is ignored',(t)async{
  final nav=GlobalKey<NavigatorState>();await t.pumpWidget(app(const VoiceBubble(url:'https://fixture.invalid/voice'),nav:nav));await t.tap(find.byTooltip('Play voice message'));await flush(t);
  audio.events.values.last.add(const AudioEvent(eventType:AudioEventType.duration,duration:Duration(seconds:100)));await flush(t);
  await t.drag(find.byType(Slider),const Offset(50,0));await flush(t);
  expect(audio.seeks.length,1);expect(audio.seeks.single.inSeconds,greaterThan(0));
  final seek=t.widget<Slider>(find.byType(Slider)).onChangeEnd!;
  nav.currentState!.push(MaterialPageRoute(builder:(_)=>const Scaffold(body:Text('Other route'))));await flush(t);seek(.9);await flush(t);
  expect(audio.seeks.length,1);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
 testWidgets('failed seek is explained and another explicit seek stays possible',(t)async{
  await t.pumpWidget(app(const VoiceBubble(url:'https://fixture.invalid/voice')));await t.tap(find.byTooltip('Play voice message'));await flush(t);
  audio.events.values.last.add(const AudioEvent(eventType:AudioEventType.duration,duration:Duration(seconds:100)));await flush(t);
  audio.seekFails=true;t.widget<Slider>(find.byType(Slider)).onChangeEnd!(.4);await t.pump(const Duration(seconds:31));await flush(t);
  expect(find.text('Could not move within this voice message.'),findsOneWidget);expect(t.widget<Slider>(find.byType(Slider)).onChanged,isNotNull);
  audio.seekFails=false;t.widget<Slider>(find.byType(Slider)).onChangeEnd!(.6);await flush(t);
  expect(audio.seeks,[const Duration(seconds:40),const Duration(seconds:60)]);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
 testWidgets('late seek cannot update a replacement source',(t)async{
  audio.seekPending=Completer<void>();await t.pumpWidget(app(const VoiceBubble(url:'https://fixture.invalid/old')));await t.tap(find.byTooltip('Play voice message'));await flush(t);
  audio.events.values.last.add(const AudioEvent(eventType:AudioEventType.duration,duration:Duration(seconds:100)));await flush(t);
  t.widget<Slider>(find.byType(Slider)).onChangeEnd!(.8);await flush(t);
  await t.pumpWidget(app(const VoiceBubble(url:'https://fixture.invalid/new')));await flush(t);
  audio.seekPending!.complete();await flush(t);
  expect(t.widget<Slider>(find.byType(Slider)).value,0);expect(t.widget<Slider>(find.byType(Slider)).onChanged,isNull);
  expect(find.byTooltip('Play voice message'),findsOneWidget);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
 testWidgets('repeated taps during private download cannot stack playback',(t)async{
  final s=Download(),bytes=Completer<Uint8List>();s.pending.add(bytes);await t.pumpWidget(app(VoiceBubble(url:'https://fixture.invalid/private',session:s)));await t.tap(find.byTooltip('Play voice message'));await flush(t);expect(find.byTooltip('Loading voice message'),findsOneWidget);await t.tap(find.byTooltip('Loading voice message'));await flush(t);expect(s.reads,1);bytes.complete(Uint8List.fromList([1,2]));await flush(t);expect(audio.calls.where((c)=>c=='resume').length,1);await t.pumpWidget(const SizedBox());await flush(t);
 });
 testWidgets('disposed download can never reach decoder or speaker',(t)async{
  final s=Download(),bytes=Completer<Uint8List>();s.pending.add(bytes);await t.pumpWidget(app(VoiceBubble(url:'https://fixture.invalid/private',session:s)));await t.tap(find.byTooltip('Play voice message'));await flush(t);await t.pumpWidget(const SizedBox());bytes.complete(Uint8List.fromList([1]));await flush(t);expect(audio.calls,contains('dispose'));expect(audio.calls, isNot(contains('source')));expect(t.takeException(),isNull);
 });
 for(final at in ['download','decoder','playing']){
 testWidgets('background while $at pauses and cannot auto-resume',(t)async{
  final s=Download(),bytes=Completer<Uint8List>();if(at=='download')s.pending.add(bytes);if(at=='decoder')audio.prepare=Completer<void>();
  await t.pumpWidget(app(VoiceBubble(url:'https://fixture.invalid/private',session:s)));await t.tap(find.byTooltip('Play voice message'));await flush(t);
  t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);await flush(t);if(at=='download')bytes.complete(Uint8List.fromList([1]));if(at=='decoder')audio.prepare!.complete();await flush(t);final before=audio.calls.where((c)=>c=='resume').length;expect(before,at=='playing'?1:0);t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);await flush(t);expect(audio.calls.where((c)=>c=='resume').length,before);await t.pumpWidget(const SizedBox());await flush(t);
 });}
 testWidgets('covering a playing route pauses and returning needs explicit Play',(t)async{
  final nav=GlobalKey<NavigatorState>();await t.pumpWidget(app(VoiceBubble(url:'https://fixture.invalid/voice'),nav:nav));await t.tap(find.byTooltip('Play voice message'));await flush(t);nav.currentState!.push(MaterialPageRoute(builder:(_)=>const Scaffold(body:Text('Other screen'))));await flush(t);expect(audio.calls,contains('pause'));nav.currentState!.pop();await flush(t);expect(find.byTooltip('Play voice message'),findsOneWidget);expect(audio.calls.where((c)=>c=='resume').length,1);await t.pumpWidget(const SizedBox());await flush(t);
 });
 testWidgets('pause then play resumes the same authenticated source without downloading again',(t)async{
  final s=Download();await t.pumpWidget(app(VoiceBubble(url:'https://fixture.invalid/private',session:s)));await t.tap(find.byTooltip('Play voice message'));await flush(t);await t.tap(find.byTooltip('Pause voice message'));await flush(t);await t.tap(find.byTooltip('Play voice message'));await flush(t);expect(s.reads,1);expect(audio.calls.where((c)=>c=='source').length,1);expect(audio.calls.where((c)=>c=='resume').length,2);await t.pumpWidget(const SizedBox());await flush(t);
 });
 testWidgets('failed private fetch offers a new explicit attempt',(t)async{
  final s=Download(),bytes=Completer<Uint8List>();s.pending.add(bytes);await t.pumpWidget(app(VoiceBubble(url:'https://fixture.invalid/private',session:s)));await t.tap(find.byTooltip('Play voice message'));await flush(t);bytes.completeError(StateError('Fixture download failed'));await flush(t);expect(find.text('Could not play this voice message.'),findsOneWidget);await t.tap(find.byTooltip('Play voice message'));await flush(t);expect(s.reads,2);expect(find.byTooltip('Pause voice message'),findsOneWidget);await t.pumpWidget(const SizedBox());await flush(t);
 });
 testWidgets('changing source invalidates an old private download',(t)async{
  final s=Download(),old=Completer<Uint8List>();s.pending.add(old);await t.pumpWidget(app(VoiceBubble(url:'https://fixture.invalid/old',session:s)));await t.tap(find.byTooltip('Play voice message'));await flush(t);await t.pumpWidget(app(VoiceBubble(url:'https://fixture.invalid/new',session:s)));old.complete(Uint8List.fromList([1]));await flush(t);expect(audio.calls,isNot(contains('source')));await t.tap(find.byTooltip('Play voice message'));await flush(t);expect(s.reads,2);expect(audio.calls.where((c)=>c=='resume').length,1);await t.pumpWidget(const SizedBox());await flush(t);
 });
 testWidgets('covered private download cannot load or play after returning',(t)async{
  final s=Download(),bytes=Completer<Uint8List>();s.pending.add(bytes);final nav=GlobalKey<NavigatorState>();await t.pumpWidget(app(VoiceBubble(url:'https://fixture.invalid/private',session:s),nav:nav));await t.tap(find.byTooltip('Play voice message'));await flush(t);nav.currentState!.push(MaterialPageRoute(builder:(_)=>const Scaffold(body:Text('Covered'))));await flush(t);bytes.complete(Uint8List.fromList([1]));await flush(t);nav.currentState!.pop();await flush(t);expect(audio.calls,isNot(contains('source')));expect(find.byTooltip('Play voice message'),findsOneWidget);await t.pumpWidget(const SizedBox());await flush(t);
 });
 testWidgets('decoder failure can be retried explicitly and completion resets the control',(t)async{
  audio.fail=true;await t.pumpWidget(app(const VoiceBubble(url:'https://fixture.invalid/voice')));await t.tap(find.byTooltip('Play voice message'));await flush(t);await t.pump(const Duration(seconds:31));await flush(t);expect(find.text('Could not play this voice message.'),findsOneWidget);audio.fail=false;await t.tap(find.byTooltip('Play voice message'));await flush(t);expect(find.byTooltip('Pause voice message'),findsOneWidget);audio.events.values.last.add(const AudioEvent(eventType:AudioEventType.complete));await flush(t);expect(find.byTooltip('Play voice message'),findsOneWidget);await t.pumpWidget(const SizedBox());await flush(t);
 });
 for(final lang in ['en','ne']){for(final brightness in [Brightness.light,Brightness.dark]){
 testWidgets('own and received voice controls retain contrast $lang ${brightness.name}',(t)async{
  prefs.lang=lang;addTearDown(()=>prefs.lang='en');t.view.physicalSize=const Size(320,640);t.view.devicePixelRatio=1;addTearDown(t.view.resetPhysicalSize);addTearDown(t.view.resetDevicePixelRatio);final theme=buildTheme(brightness,fontFamily:'Roboto',fontFamilyFallback:['NotoDev']);final s=theme.colorScheme;
  await t.pumpWidget(RepaintBoundary(key:const ValueKey('voice-shot'),child:MaterialApp(theme:theme,debugShowCheckedModeBanner:false,builder:(c,w)=>MediaQuery(data:MediaQuery.of(c).copyWith(textScaler:TextScaler.linear(1.8)),child:w!),home:Scaffold(body:Center(child:Column(mainAxisSize:MainAxisSize.min,children:[for(final own in [false,true])Padding(padding:const EdgeInsets.all(12),child:Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:own?s.primary:s.surfaceContainerHigh,borderRadius:BorderRadius.circular(16)),child:DefaultTextStyle(style:theme.textTheme.bodyMedium!.copyWith(color:own?s.onPrimary:s.onSurface),child:const VoiceBubble(url:'https://fixture.invalid/voice'))))]))))));
  await t.pump();for(final button in t.widgetList<IconButton>(find.byType(IconButton)).toList()){button.onPressed?.call();await flush(t);}for(final e in audio.events.values){e.add(const AudioEvent(eventType:AudioEventType.duration,duration:Duration(seconds:100)));}await flush(t);expect(t.takeException(),isNull);await t.runAsync(()async{final boundary=t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('voice-shot')));final image=await boundary.toImage(pixelRatio:2);final bytes=await image.toByteData(format:ui.ImageByteFormat.png);Directory('test/renders').createSync(recursive:true);File('test/renders/voice_${lang}_${brightness.name}.png').writeAsBytesSync(bytes!.buffer.asUint8List());});
  final previewSlider=t.widget<Slider>(find.byType(Slider).last);previewSlider.onChanged!(.75);await t.pump();
  expect(find.text('1:15 / 1:40'),findsOneWidget);
  await t.runAsync(()async{final boundary=t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('voice-shot')));final image=await boundary.toImage(pixelRatio:2);final bytes=await image.toByteData(format:ui.ImageByteFormat.png);File('test/renders/voice_seek_preview_${lang}_${brightness.name}.png').writeAsBytesSync(bytes!.buffer.asUint8List());});
  audio.events.values.last.add(const AudioEvent(eventType:AudioEventType.complete));await flush(t);
  final completed=find.byType(VoiceBubble).last;
  expect(find.descendant(of:completed,matching:find.byTooltip(t_('Play voice message'))),findsOneWidget);
  expect(t.widget<Slider>(find.descendant(of:completed,matching:find.byType(Slider))).onChanged,isNull);
  await t.runAsync(()async{final boundary=t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('voice-shot')));final image=await boundary.toImage(pixelRatio:2);final bytes=await image.toByteData(format:ui.ImageByteFormat.png);File('test/renders/voice_complete_${lang}_${brightness.name}.png').writeAsBytesSync(bytes!.buffer.asUint8List());});
  await t.tap(find.descendant(of:completed,matching:find.byType(IconButton)));await flush(t);
  audio.events.values.last.addError(StateError('Fixture visible playback failure'));await flush(t);
  expect(find.byType(CircularProgressIndicator),findsNothing);expect(t.takeException(),isNull);
  await t.runAsync(()async{final boundary=t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('voice-shot')));final image=await boundary.toImage(pixelRatio:2);final bytes=await image.toByteData(format:ui.ImageByteFormat.png);File('test/renders/voice_runtime_${lang}_${brightness.name}.png').writeAsBytesSync(bytes!.buffer.asUint8List());});await t.pumpWidget(const SizedBox());await flush(t);
 });}}

}

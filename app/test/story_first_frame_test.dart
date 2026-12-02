// Controlled decoded-frame fixtures, not network/device evidence.
import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import 'profile_journey_test.dart' as review;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/stories_page.dart';
class HeldImage extends ImageProvider<HeldImage> {
  final pending=Completer<ImageInfo>();
  @override Future<HeldImage> obtainKey(ImageConfiguration c)=>SynchronousFuture(this);
  @override ImageStreamCompleter loadImage(HeldImage k,ImageDecoderCallback decode)=>OneFrameImageStreamCompleter(pending.future);
}
class StoryRead extends Session {
  StoryRead(){user={'public_id':'reader','username':'reader'};}
  final reads=<String>[];
  @override Future<dynamic> call(String m,String p,{Map<String,dynamic>? body,Map<String,String>? query})async{reads.add('$m $p');return {};}
}
Map<String,dynamic> group()=>{'author':{'public_id':'author','username':'author'},'items':[
 for(final i in [1,2]){'public_id':'story-$i','url':'https://fixture.invalid/$i.png','caption':'Caption $i','type':'image','created_at':'2026-11-26T00:00:00Z'},
]};
Future<void> flush(WidgetTester t)async{await t.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:20)));await t.pump();await t.pump(const Duration(milliseconds:100));}
Future<ImageInfo> frame(WidgetTester t)async=> (await t.runAsync(()async{final r=ui.PictureRecorder();Canvas(r).drawRect(const Rect.fromLTWH(0,0,20,20),Paint()..color=Colors.blue);return ImageInfo(image:await r.endRecording().toImage(20,20));}))!;
void main(){
 setUpAll(()async{await (FontLoader('Roboto')..addFont(Future.value(ByteData.sublistView(File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf').readAsBytesSync())))).load();});
 testWidgets('image story does not advance until first decoded frame then gets full reading time',(t)async{
  final one=HeldImage(),two=HeldImage();storyImageProvider=(u)=>u.endsWith('1.png')?one:two;addTearDown(()=>storyImageProvider=null);
  final s=StoryRead();await t.pumpWidget(MaterialApp(home:StoryViewer(session:s,group:group())));await flush(t);
  await t.pump(const Duration(seconds:12));expect(find.text('Caption 1'),findsOneWidget);expect(s.reads,['POST /stories/story-1/view']);
  one.pending.complete(await frame(t));await flush(t);
  await t.pump(const Duration(seconds:5));expect(find.text('Caption 1'),findsOneWidget);
  await t.pump(const Duration(seconds:2));await flush(t);expect(find.text('Caption 2'),findsOneWidget);
  await t.pump(const Duration(seconds:12));expect(find.text('Caption 2'),findsOneWidget);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
 testWidgets('failed story photo recovery scrolls in short large-text viewport',(t)async{
  t.view.physicalSize=const Size(320,160);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
  final broken=HeldImage();storyImageProvider=(_)=>broken;addTearDown(()=>storyImageProvider=null);
  final s=StoryRead();await t.pumpWidget(RepaintBoundary(key:const ValueKey('review'),child:MaterialApp(debugShowCheckedModeBanner:false,theme:ThemeData(fontFamily:'Roboto'),builder:(c,w)=>MediaQuery(data:MediaQuery.of(c).copyWith(textScaler:const TextScaler.linear(1.8)),child:w!),home:StoryViewer(session:s,group:group()))));await flush(t);
  broken.pending.completeError(StateError('Fixture failed photo'));await flush(t);expect(t.takeException(),isNull);
  final retry=find.text('Try again');await t.ensureVisible(retry);await t.pump();expect(retry.hitTestable(),findsOneWidget);
  await review.shot(t,'story-photo-short-retry');
  await t.ensureVisible(find.text('Photo could not load'));await t.pump();await review.shot(t,'story-photo-short-message');
  await t.pumpWidget(const SizedBox());await flush(t);
 });
 testWidgets('failed image remains readable as an error and retry waits for replacement frame',(t)async{
  t.view.physicalSize=const Size(320,640);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
  final broken=HeldImage(),replacement=HeldImage();var provider=broken;storyImageProvider=(_)=>provider;addTearDown(()=>storyImageProvider=null);
  final s=StoryRead();await t.pumpWidget(RepaintBoundary(key:const ValueKey('review'),child:MaterialApp(debugShowCheckedModeBanner:false,theme:ThemeData(fontFamily:'Roboto'),builder:(c,w)=>MediaQuery(data:MediaQuery.of(c).copyWith(textScaler:const TextScaler.linear(1.8)),child:w!),home:StoryViewer(session:s,group:group()))));await flush(t);
  broken.pending.completeError(StateError('Fixture image failed'));await flush(t);expect(find.text('Photo could not load'),findsOneWidget);await review.shot(t,'story-frame-error');
  await t.pump(const Duration(seconds:12));expect(find.text('Caption 1'),findsOneWidget);
  provider=replacement;await t.tap(find.text('Try again'));await flush(t);await t.pump(const Duration(seconds:12));expect(find.text('Caption 1'),findsOneWidget);
  replacement.pending.complete(await frame(t));await flush(t);await t.pump(const Duration(seconds:2));
  final bars=t.widgetList<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).toList();expect(bars.first.value,greaterThan(0));
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
}

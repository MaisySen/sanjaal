// Local reply destination continuity, no live messages.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:sanjaal/main.dart' show buildTheme;
import 'package:sanjaal/ui.dart' show prefs;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/story_reply_page.dart';
class ReplyDestination extends Session {
 ReplyDestination(){user={'public_id':'reader'};storyRepliesEnabled=true;}
 final paths=<String>[];final bodies=<Map<String,dynamic>>[];final held=Completer<dynamic>();
 @override Future<dynamic> call(String method,String path,{Map<String,dynamic>? body,Map<String,String>? query}){paths.add(path);bodies.add(Map.of(body!));return held.future;}
}
Widget host(Session s,String story,String author)=>MaterialApp(home:StoryReplyPage(session:s,storyId:story,authorName:author));
void main(){
 for(final lang in ['en','ne']){for(final brightness in [Brightness.light,Brightness.dark]){
 testWidgets('retired story reply display $lang ${brightness.name}',(t)async{
  prefs.lang=lang;addTearDown(()=>prefs.lang='en');
  for(final f in [('Roboto','${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf'),('NotoDev','assets/fonts/NotoSansDevanagari.ttf')]){await (FontLoader(f.$1)..addFont(Future.value(ByteData.sublistView(File(f.$2).readAsBytesSync())))).load();}
  t.view.physicalSize=const Size(320,640);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
  final s=ReplyDestination(),key=GlobalKey();
  Widget page(String story)=>RepaintBoundary(key:key,child:MaterialApp(debugShowCheckedModeBanner:false,theme:buildTheme(brightness,fontFamily:'Roboto',fontFamilyFallback:['NotoDev']),builder:(c,w)=>MediaQuery(data:MediaQuery.of(c).copyWith(textScaler:const TextScaler.linear(1.8)),child:w!),home:StoryReplyPage(session:s,storyId:story,authorName:'@owner')));
  await t.pumpWidget(page('first'));await t.enterText(find.byType(TextField),'Do not move this draft');await t.pump();
  await t.pumpWidget(page('replacement'));await t.pumpAndSettle();expect(find.byType(TextField),findsNothing);expect(t.takeException(),isNull);
  await t.runAsync(()async{final image=await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio:2);final data=await image.toByteData(format:ui.ImageByteFormat.png);File('test/renders/story_reply_destination_${lang}_${brightness.name}.png').writeAsBytesSync(data!.buffer.asUint8List());});
  await t.pumpWidget(const SizedBox());await t.pump();
 });}}
 testWidgets('a draft cannot silently move to a replacement story owner',(t)async{
  final s=ReplyDestination();await t.pumpWidget(host(s,'first-story','@first'));
  await t.enterText(find.byType(TextField),'Only for the first owner');await t.pump();
  final send=t.widget<FilledButton>(find.widgetWithText(FilledButton,'Send reply')).onPressed!;
  await t.pumpWidget(host(s,'second-story','@second'));await t.pump();send();await t.pump();
  expect(s.paths,isEmpty);expect(find.text('Only for the first owner'),findsNothing);expect(find.byType(TextField),findsNothing);
  await t.pumpWidget(const SizedBox());await t.pump();expect(t.takeException(),isNull);
 });
 for(final failure in [false,true]){
 testWidgets('old reply completion cannot confirm replacement story failure=$failure',(t)async{
  final s=ReplyDestination();await t.pumpWidget(host(s,'first-story','@first'));
  await t.enterText(find.byType(TextField),'First owner message');await t.pump();await t.tap(find.text('Send reply'));await t.pump();
  await t.pumpWidget(host(s,'second-story','@second'));await t.pump();
  if(failure){s.held.completeError(StateError('Fixture old reply failure'));}else{s.held.complete({'message':{'kind':'storyreply','client_id':s.bodies.single['client_id']}});}await t.pump();await t.pump();
  expect(s.paths,['/stories/first-story/reply']);expect(find.text('Reply sent. Find it in your chat.'),findsNothing);expect(find.text('@second'),findsNothing);
  expect(find.byType(TextField),findsNothing);await t.pumpWidget(const SizedBox());await t.pump();expect(t.takeException(),isNull);
 });}
 testWidgets('display-name refresh for the same story retains draft',(t)async{
  final s=ReplyDestination();await t.pumpWidget(host(s,'first-story','@first'));await t.enterText(find.byType(TextField),'Keep this draft');await t.pump();
  await t.pumpWidget(host(s,'first-story','First owner'));await t.pump();expect(find.text('Keep this draft'),findsOneWidget);expect(find.text('First owner'),findsOneWidget);expect(s.paths,isEmpty);
  await t.pumpWidget(const SizedBox());await t.pump();expect(t.takeException(),isNull);
 });
}

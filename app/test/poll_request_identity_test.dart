// Controlled local vote requests only, no production writes.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:sanjaal/main.dart' show buildTheme;
import 'package:sanjaal/ui.dart' show prefs;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/poll_card.dart';
import 'poll_test.dart' show poll;

class VoteSession extends Session {
  VoteSession(){user={'public_id':'reader'};}
  final requests=<String>[];
  final pending=<Completer<dynamic>>[];
  @override Future<dynamic> call(String method,String path,{Map<String,dynamic>? body,Map<String,String>? query,bool auth=true}) {
    requests.add('$method $path');return pending.removeAt(0).future;
  }
  void retire(){user=null;notifyListeners();}
}
Widget host(Session s,Map<String,dynamic> post)=>MaterialApp(home:Scaffold(body:PollCard(session:s,post:post)));
Future<void> flush(WidgetTester t)async{await t.pump();await t.pump(const Duration(milliseconds:100));}
void main(){
 for(final malformed in ['missing','count-type','negative','sum','choice','wrong-vote','changed-option','duplicate']) {
 testWidgets('malformed vote receipt preserves confirmed poll $malformed',(t)async{
  final s=VoteSession(),pending=Completer<dynamic>();s.pending.add(pending);
  final post=<String,dynamic>{'public_id':'first','poll':poll(a:2)};
  await t.pumpWidget(host(s,post));await t.tap(find.text('Saturday'));await flush(t);
  final receipt=poll(mine:0,a:3);
  switch(malformed){
   case 'missing':receipt.remove('options');break;
   case 'count-type':(receipt['options'] as List)[0]['votes']='3';break;
   case 'negative':(receipt['options'] as List)[0]['votes']=-1;break;
   case 'sum':receipt['total_votes']=9;break;
   case 'choice':receipt['my_choice']=8;break;
   case 'wrong-vote':receipt['my_choice']=1;break;
   case 'changed-option':(receipt['options'] as List)[0]['text']='Different poll';break;
   case 'duplicate':(receipt['options'] as List)[1]['choice']=0;break;
  }
  pending.complete({'poll':receipt});await flush(t);
  expect(t.takeException(),isNull);expect(find.text('2 votes'),findsOneWidget);
  expect(find.text('Could not save your vote. Try again.'),findsOneWidget);expect(post['poll'],poll(a:2));
  expect(t.widget<OutlinedButton>(find.byType(OutlinedButton).first).onPressed,isNotNull);
  await t.pumpWidget(const SizedBox());await flush(t);
 });}
 testWidgets('old receipt cannot unlock a pending vote for the replacement poll',(t)async{
  final s=VoteSession(),old=Completer<dynamic>(),fresh=Completer<dynamic>();s.pending.addAll([old,fresh]);
  await t.pumpWidget(host(s,{'public_id':'first','poll':poll()}));await t.tap(find.text('Saturday'));await flush(t);
  final second=<String,dynamic>{'public_id':'second','poll':poll(a:2)};
  await t.pumpWidget(host(s,second));await t.tap(find.text('Sunday'));await flush(t);
  old.complete({'poll':poll(mine:0,a:1)});await flush(t);
  expect(find.byType(CircularProgressIndicator),findsOneWidget);
  expect(t.widget<OutlinedButton>(find.byType(OutlinedButton).first).onPressed,isNull);
  expect(second['poll'],poll(a:2));
  fresh.complete({'poll':poll(mine:1,a:2,b:1)});await flush(t);
  expect(find.text('3 votes'),findsOneWidget);expect(find.text('Remove vote'),findsOneWidget);
  expect(s.requests,['POST /posts/first/poll/vote','POST /posts/second/poll/vote']);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
 for(final lang in ['en','ne']){for(final brightness in [Brightness.light,Brightness.dark]){
 testWidgets('replacement poll presentation $lang ${brightness.name}',(t)async{
  prefs.lang=lang;addTearDown(()=>prefs.lang='en');
  for(final f in [('MaterialIcons','${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),('Roboto','${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf'),('NotoDev','assets/fonts/NotoSansDevanagari.ttf')]){await (FontLoader(f.$1)..addFont(Future.value(ByteData.sublistView(File(f.$2).readAsBytesSync())))).load();}
  t.view.physicalSize=const Size(320,640);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
  final s=VoteSession(),old=Completer<dynamic>();s.pending.add(old);final key=GlobalKey();
  Widget album(Map<String,dynamic> post)=>RepaintBoundary(key:key,child:MaterialApp(debugShowCheckedModeBanner:false,theme:buildTheme(brightness,fontFamily:'Roboto',fontFamilyFallback:['NotoDev']),builder:(c,w)=>MediaQuery(data:MediaQuery.of(c).copyWith(textScaler:const TextScaler.linear(1.8)),child:w!),home:Scaffold(body:SafeArea(child:SingleChildScrollView(padding:const EdgeInsets.all(16),child:PollCard(session:s,post:post))))));
  await t.pumpWidget(album({'public_id':'first','poll':poll()}));await t.tap(find.text('Saturday'));await flush(t);
  await t.pumpWidget(album({'public_id':'second','poll':poll(a:2)}));await flush(t);old.complete({'poll':poll(mine:0,a:1)});await flush(t);
  expect(find.byType(CircularProgressIndicator),findsNothing);expect(t.takeException(),isNull);
  await t.runAsync(()async{final image=await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio:2);final data=await image.toByteData(format:ui.ImageByteFormat.png);File('test/renders/poll_identity_${lang}_${brightness.name}.png').writeAsBytesSync(data!.buffer.asUint8List());});
  final malformed=Completer<dynamic>();s.pending.add(malformed);await t.tap(find.text('Saturday'));await flush(t);
  malformed.complete({'poll':poll(mine:0,a:3)..['total_votes']=99});await flush(t);
  expect(find.byType(CircularProgressIndicator),findsNothing);expect(t.takeException(),isNull);
  await t.runAsync(()async{final image=await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio:2);final data=await image.toByteData(format:ui.ImageByteFormat.png);File('test/renders/poll_receipt_${lang}_${brightness.name}.png').writeAsBytesSync(data!.buffer.asUint8List());});
  await t.pumpWidget(const SizedBox());await flush(t);
 });}}
 for(final failure in [false,true]){
  testWidgets('pending vote cannot overwrite a replacement poll failure=$failure',(t)async{
   final s=VoteSession(),old=Completer<dynamic>();s.pending.add(old);
   final first=<String,dynamic>{'public_id':'first','poll':poll()},second=<String,dynamic>{'public_id':'second','poll':poll(a:2)};
   await t.pumpWidget(host(s,first));await t.tap(find.text('Saturday'));await flush(t);
   await t.pumpWidget(host(s,second));await flush(t);
   expect(find.text('2 votes'),findsOneWidget);expect(find.byType(CircularProgressIndicator),findsNothing);
   if(failure){old.completeError(StateError('Fixture retired vote failure'));}else{old.complete({'poll':poll(mine:0,a:1)});}await flush(t);
   expect(find.text('2 votes'),findsOneWidget);expect(find.text('Remove vote'),findsNothing);
   expect(second['poll'],poll(a:2));expect(t.takeException(),isNull);
   await t.pumpWidget(const SizedBox());await flush(t);
  });
 }
 testWidgets('saved old poll callback cannot vote on replacement post',(t)async{
  final s=VoteSession(),pending=Completer<dynamic>();s.pending.add(pending);
  await t.pumpWidget(host(s,{'public_id':'first','poll':poll()}));
  final old=t.widget<OutlinedButton>(find.byType(OutlinedButton).first).onPressed!;
  await t.pumpWidget(host(s,{'public_id':'second','poll':poll(a:2)}));await flush(t);
  old();await flush(t);expect(s.requests,isEmpty);
  await t.pumpWidget(const SizedBox());await flush(t);
 });
 testWidgets('retired session clears poll and rejects saved vote callback',(t)async{
  final s=VoteSession(),pending=Completer<dynamic>();s.pending.add(pending);
  await t.pumpWidget(host(s,{'public_id':'first','poll':poll()}));
  final old=t.widget<OutlinedButton>(find.byType(OutlinedButton).first).onPressed!;
  s.retire();await flush(t);old();await flush(t);
  expect(s.requests,isEmpty);expect(find.text('Saturday'),findsNothing);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
 testWidgets('late vote receipt cannot modify the retired post map',(t)async{
  final s=VoteSession(),pending=Completer<dynamic>();s.pending.add(pending);
  final post=<String,dynamic>{'public_id':'first','poll':poll()};
  await t.pumpWidget(host(s,post));await t.tap(find.text('Saturday'));await flush(t);
  s.retire();await flush(t);pending.complete({'poll':poll(mine:0,a:1)});await flush(t);
  expect(post['poll'],poll());expect(find.text('Saturday'),findsNothing);
  await t.pumpWidget(const SizedBox());await flush(t);expect(t.takeException(),isNull);
 });
}

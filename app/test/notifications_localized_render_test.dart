// Synthetic notifications only, not device/push delivery evidence.
import 'dart:io';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/notifications_page.dart';
import 'package:sanjaal/main.dart';
import 'package:sanjaal/ui.dart';
import 'upload_center_test.dart' as helpers;
Future<void> shotActivity(WidgetTester t,String name)async{await t.runAsync(()async{final image=await t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('activity-review'))).toImage(pixelRatio:2);final data=await image.toByteData(format:ui.ImageByteFormat.png);File('test/renders/$name.png').writeAsBytesSync(data!.buffer.asUint8List());image.dispose();});}
void main(){
 setUpAll(()async{for(final p in [('Roboto','${Platform.environment['FLUTTER_ROOT']??''}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf'),('NotoDev','assets/fonts/NotoSansDevanagari.ttf'),('MaterialIcons','${Platform.environment['FLUTTER_ROOT']??''}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf')]){final f=File(p.$2);if(f.existsSync()){final loader=FontLoader(p.$1)..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));await loader.load();}}});
 testWidgets('retained notifications and refresh retry stay reachable in short large-text viewport',(t)async{
  prefs.lang='en';t.view.physicalSize=const Size(320,160);t.view.devicePixelRatio=1;addTearDown(t.view.reset);var reads=0;
  await helpers.fixture(t,(session,c)async{
   await t.pumpWidget(RepaintBoundary(key:const ValueKey('activity-review'),child:MaterialApp(debugShowCheckedModeBanner:false,theme:buildTheme(Brightness.light,fontFamily:'Roboto'),builder:(c,w)=>MediaQuery(data:MediaQuery.of(c).copyWith(textScaler:const TextScaler.linear(1.8)),child:w!),home:NotificationsPage(session:session))));await helpers.flush(t);
   await t.tap(find.byTooltip('Refresh'));await helpers.flush(t);expect(t.takeException(),isNull);
   expect(t.getSize(find.byType(ListView)).height,greaterThan(24));
   await shotActivity(t,'activity-short-refresh');expect(find.text('Try again').hitTestable(),findsOneWidget);
   t.state<ScrollableState>(find.descendant(of:find.byType(ListView),matching:find.byType(Scrollable)).first).position.jumpTo(84);await t.pumpAndSettle();expect(find.text('@asha started following you').hitTestable(),findsOneWidget);await shotActivity(t,'activity-short-retained');
   await t.drag(find.byType(ListView),const Offset(0,500));await t.pumpAndSettle();await t.tap(find.text('Try again'));await helpers.flush(t);expect(reads,3);expect(t.takeException(),isNull);
  },respond:(_)async=>++reads==2?helpers.json({'data':[{'type':'unexpected'}]}):helpers.json({'data':[{'type':'follow','actor':'asha','created_at':'2026-11-17T06:00:00Z'}]}));
 });
 for(final lang in ['en','ne']){
 testWidgets('initial activity error remains recoverable in short viewport $lang',(t)async{
  prefs.lang=lang;addTearDown(()=>prefs.lang='en');t.view.physicalSize=const Size(320,240);t.view.devicePixelRatio=1;addTearDown(t.view.reset);var reads=0;
  await helpers.fixture(t,(session,c)async{
   await t.pumpWidget(RepaintBoundary(key:const ValueKey('activity-review'),child:MaterialApp(debugShowCheckedModeBanner:false,theme:buildTheme(Brightness.dark,fontFamily:'Roboto',fontFamilyFallback:['NotoDev']),builder:(c,w)=>MediaQuery(data:MediaQuery.of(c).copyWith(textScaler:const TextScaler.linear(1.8)),child:w!),home:NotificationsPage(session:session))));await helpers.flush(t);expect(t.takeException(),isNull);
   final scroll=find.byType(SingleChildScrollView).first;
   await t.drag(scroll,const Offset(0,400));await t.pumpAndSettle();await shotActivity(t,'activity-short-top-$lang');
   await t.drag(scroll,const Offset(0,-400));await t.pumpAndSettle();final retry=find.text(t_('Try again'));expect(retry.hitTestable(),findsOneWidget);await shotActivity(t,'activity-short-end-$lang');
   await t.tap(retry);await helpers.flush(t);expect(reads,2);expect(find.text(t_('Nothing yet')),findsOneWidget);expect(t.takeException(),isNull);
  },respond:(_)async=>++reads==1?helpers.json({'data':[{'type':'unexpected'}]}):helpers.json({'data':[]}));
 });}
 for(final lang in ['en','ne']){for(final brightness in [Brightness.dark,Brightness.light]){
 testWidgets('localized activity and recovery narrow large text $lang ${brightness.name}',(t)async{
  prefs.lang=lang;addTearDown(()=>prefs.lang='en');t.view.physicalSize=const Size(320,640);t.view.devicePixelRatio=1;addTearDown(t.view.reset);var reads=0;
  await helpers.fixture(t,(session,c)async{
   await t.pumpWidget(RepaintBoundary(key:const ValueKey('activity-review'),child:MaterialApp(debugShowCheckedModeBanner:false,theme:buildTheme(brightness,fontFamily:'Roboto',fontFamilyFallback:['NotoDev']),builder:(context,w)=>MediaQuery(data:MediaQuery.of(context).copyWith(textScaler:TextScaler.linear(1.8)),child:w!),home:NotificationsPage(session:session))));await helpers.flush(t);
   await t.tap(find.byTooltip(t_('Refresh')));await helpers.flush(t);expect(t.takeException(),isNull);
   await t.runAsync(()async{final image=await t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('activity-review'))).toImage(pixelRatio:2);final data=await image.toByteData(format:ui.ImageByteFormat.png);File('test/renders/activity_localized_${lang}_${brightness.name}.png').writeAsBytesSync(data!.buffer.asUint8List());});
   await t.drag(find.byType(ListView),const Offset(0,-400));await t.pumpAndSettle();expect(find.textContaining('@chandra'),findsOneWidget);expect(t.takeException(),isNull);
   await t.runAsync(()async{final image=await t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('activity-review'))).toImage(pixelRatio:2);final data=await image.toByteData(format:ui.ImageByteFormat.png);File('test/renders/activity_localized_${lang}_${brightness.name}_bottom.png').writeAsBytesSync(data!.buffer.asUint8List());});
  },respond:(_)async=>++reads==1?http.Response(jsonEncode({'data':[{'type':'like','actor':'asha','text':'Original caption','created_at':'2026-11-17T06:00:00Z'},{'type':'comment','actor':'bina','text':'Original words','created_at':'2026-11-17T06:00:00Z'},{'type':'follow','actor':'chandra','created_at':'2026-11-17T06:00:00Z'}]}),200,headers:{'content-type':'application/json; charset=utf-8'}):helpers.json({'data':[{'type':'unexpected'}]}));
 });}}
}

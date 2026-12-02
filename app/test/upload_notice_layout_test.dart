// Local notice layout only. No upload or retry side effects.
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/main.dart' show buildTheme;
import 'package:sanjaal/ui.dart' show prefs,t_;
import 'package:sanjaal/upload_notice.dart';
import 'profile_journey_test.dart' as review;
void main(){
 setUpAll(()async{for(final f in [('Roboto','${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf'),('NotoDev','assets/fonts/NotoSansDevanagari.ttf')]){await (FontLoader(f.$1)..addFont(Future.value(ByteData.sublistView(File(f.$2).readAsBytesSync())))).load();}});
 for(final lang in ['en','ne']){for(final keyboard in [false,true]){
 testWidgets('upload recovery actions remain reachable in short viewport $lang keyboard=$keyboard',(t)async{
  prefs.lang=lang;addTearDown(()=>prefs.lang='en');t.view.physicalSize=Size(320,keyboard?640:240);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
  var opens=0,retries=0,news=0;
  await t.pumpWidget(RepaintBoundary(key:const ValueKey('review'),child:MaterialApp(debugShowCheckedModeBanner:false,theme:buildTheme(Brightness.light,fontFamily:'Roboto',fontFamilyFallback:['NotoDev']),builder:(c,w)=>MediaQuery(data:MediaQuery.of(c).copyWith(textScaler:const TextScaler.linear(1.8),viewInsets:EdgeInsets.only(bottom:keyboard?340:0)),child:w!),home:Scaffold(body:Column(children:[UploadNotice(message:'The earlier attempt may already be posted. Check it first to avoid a duplicate. Your current draft will be kept.',openOriginal:()=>opens++,prepareNew:()=>news++),const Expanded(child:Text('Composer fixture'))])))));
  await t.pumpAndSettle();expect(t.takeException(),isNull);
  await review.shot(t,'upload-notice-top-$lang-$keyboard');
  for(final label in ['Open original','Prepare a new post']){final button=find.widgetWithText(TextButton,t_(label));await t.ensureVisible(button);await t.pumpAndSettle();expect(button.hitTestable(),findsOneWidget);await t.tap(button);}
  expect([opens,retries,news],[1,0,1]);await review.shot(t,'upload-notice-end-$lang-$keyboard');expect(t.takeException(),isNull);
  await t.pumpWidget(const SizedBox());await t.pumpAndSettle();
 });}}
}

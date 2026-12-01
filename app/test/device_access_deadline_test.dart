// Held native-channel replies only, no real settings/permission changes.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/device_access_page.dart';
import 'package:sanjaal/main.dart' show buildTheme;
import 'package:sanjaal/ui.dart' show prefs,t_;
import 'device_access_test.dart' show status;
void main(){
 setUpAll(()async{for(final f in [('Roboto','${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf'),('NotoDev','assets/fonts/NotoSansDevanagari.ttf')]){await (FontLoader(f.$1)..addFont(Future.value(ByteData.sublistView(File(f.$2).readAsBytesSync())))).load();}});
 for(final lang in ['en','ne']){for(final brightness in [Brightness.light,Brightness.dark]){
 testWidgets('held native status becomes retryable and late reply stays retired $lang ${brightness.name}',(t)async{
  prefs.lang=lang;addTearDown(()=>prefs.lang='en');t.view.physicalSize=const Size(320,640);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
  final held=Completer<dynamic>();var reads=0;
  final messenger=TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(DeviceAccessGateway.channel,(call)async{reads++;if(reads==1)return await held.future;return status(camera:'not_requested');});addTearDown(()=>messenger.setMockMethodCallHandler(DeviceAccessGateway.channel,null));
  final s=Session()..user={'public_id':'reader'};final key=GlobalKey();
  await t.pumpWidget(RepaintBoundary(key:key,child:MaterialApp(debugShowCheckedModeBanner:false,theme:buildTheme(brightness,fontFamily:'Roboto',fontFamilyFallback:['NotoDev']),builder:(c,w)=>MediaQuery(data:MediaQuery.of(c).copyWith(textScaler:const TextScaler.linear(1.8)),child:w!),home:DeviceAccessPage(session:s))));await t.pump();
  expect(reads,1);expect(find.byType(LinearProgressIndicator),findsOneWidget);
  await t.pump(const Duration(seconds:10));await t.pump();
  expect(find.text(t_('Device access could not be checked. Try again.')),findsOneWidget);expect(find.byType(LinearProgressIndicator),findsNothing);
  await t.runAsync(()async{final image=await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio:2);final data=await image.toByteData(format:ui.ImageByteFormat.png);File('test/renders/device_access_deadline_${lang}_${brightness.name}.png').writeAsBytesSync(data!.buffer.asUint8List());});
  await t.drag(find.byType(ListView),const Offset(0,-600));await t.pumpAndSettle();
  final position=t.state<ScrollableState>(find.byType(Scrollable).first).position;expect(position.extentAfter,0);
  await t.runAsync(()async{final image=await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio:2);final data=await image.toByteData(format:ui.ImageByteFormat.png);File('test/renders/device_access_deadline_end_${lang}_${brightness.name}.png').writeAsBytesSync(data!.buffer.asUint8List());});
  await t.drag(find.byType(ListView),const Offset(0,600));await t.pumpAndSettle();
  await t.tap(find.text(t_('Check again')));await t.pump();await t.pump();expect(find.text(t_('Not requested')),findsOneWidget);
  held.complete(status());await t.pump();await t.pump();expect(find.text(t_('Allowed')),findsNothing);
  await t.pumpWidget(const SizedBox());await t.pump();expect(t.takeException(),isNull);
 });}}
 testWidgets('held native settings launch times out and explicit retry can succeed',(t)async{
  final held=Completer<dynamic>();var opens=0;
  final messenger=TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(DeviceAccessGateway.channel,(call)async{if(call.method=='status')return status();opens++;if(opens==1)return await held.future;return true;});addTearDown(()=>messenger.setMockMethodCallHandler(DeviceAccessGateway.channel,null));
  final s=Session()..user={'public_id':'reader'};await t.pumpWidget(MaterialApp(home:DeviceAccessPage(session:s)));await t.pump();await t.pump();
  await t.tap(find.text('Open device settings'));await t.pump();await t.pump(const Duration(seconds:10));await t.pump();
  expect(find.text('Device settings could not be opened. Try again.'),findsOneWidget);expect(find.text('Opening settings...'),findsNothing);
  await t.tap(find.text('Open device settings'));await t.pump();await t.pump();expect(opens,2);
  held.complete(false);await t.pump();await t.pump();expect(find.text('Opening settings...'),findsNothing);
  await t.pumpWidget(const SizedBox());await t.pump();expect(t.takeException(),isNull);
 });
}

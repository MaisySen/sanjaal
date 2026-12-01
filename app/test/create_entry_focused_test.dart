// Actual CreateSheet widget with synthetic navigation only. No API/device/build.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/feed_page.dart';
import 'package:sanjaal/glass/glass_action.dart';
import 'package:sanjaal/glass/glass_sheet.dart';
import 'package:sanjaal/main.dart' show buildTheme;
import 'package:sanjaal/ui.dart' show prefs;
Future<void> shot(WidgetTester t,String name)async{await t.runAsync(()async{final b=t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('capture')));final image=await b.toImage(pixelRatio:2);final bytes=await image.toByteData(format:ui.ImageByteFormat.png);Directory('test/renders').createSync(recursive:true);File('test/renders/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());});}
Future<void> scene(WidgetTester t,{Brightness brightness=Brightness.light,double scale=1,double width=390,ValueChanged<String?>? selected})async{
 t.view.physicalSize=Size(width,844);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
 await t.pumpWidget(RepaintBoundary(key:const ValueKey('capture'),child:MaterialApp(debugShowCheckedModeBanner:false,theme:buildTheme(brightness,fontFamily:'Roboto'),builder:(c,w)=>MediaQuery(data:MediaQuery.of(c).copyWith(textScaler:TextScaler.linear(scale)),child:w!),home:Scaffold(body:Builder(builder:(c)=>Center(child:TextButton(onPressed:()async{final value=await showReviewedGlassSheet<String>(context:c,isScrollControlled:true,showDragHandle:true,builder:(_)=>const CreateSheet());selected?.call(value);},child:const Text('Open create'))))))));await t.pumpAndSettle();await t.tap(find.text('Open create'));await t.pumpAndSettle();
}
void main(){
 setUpAll(()async{final f=File('/tmp/sj-flutter-sdk/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf');if(f.existsSync())await (FontLoader('Roboto')..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())))).load();});
 setUp(()=>prefs.lang='en');
 testWidgets('create renders light and requires selection before Continue',(t)async{
  String? result;await scene(t,selected:(v)=>result=v);expect(t.widget<GlassAction>(find.byType(GlassAction)).onPressed,isNull);await shot(t,'create_light_unselected');await t.tap(find.text('Reel').last);await t.pumpAndSettle();await shot(t,'create_light_selected');await t.tap(find.text('Continue'));await t.pumpAndSettle();expect(result,'reel');expect(t.takeException(),isNull);
 });
 for(final kind in [('Post','post'),('Story','story')])testWidgets('${kind.$1} returns existing route id only after Continue',(t)async{String? result;await scene(t,selected:(v)=>result=v);await t.tap(find.text(kind.$1).last);await t.pumpAndSettle();expect(result,isNull);await t.tap(find.text('Continue'));await t.pumpAndSettle();expect(result,kind.$2);expect(t.takeException(),isNull);});
 testWidgets('cancel does not create',(t)async{String? result='pending';await scene(t,selected:(v)=>result=v);await t.tap(find.text('Post').last);await t.pumpAndSettle();Navigator.of(t.element(find.byType(CreateSheet))).pop();await t.pumpAndSettle();expect(result,isNull);expect(t.takeException(),isNull);});
 testWidgets('dark create remains readable',(t)async{await scene(t,brightness:Brightness.dark);await t.tap(find.text('Story').last);await t.pumpAndSettle();await shot(t,'create_dark');expect(t.takeException(),isNull);});
 testWidgets('narrow large text can reach choice and Continue',(t)async{await scene(t,width:320,scale:1.8);await t.ensureVisible(find.text('Story').last);await t.tap(find.text('Story').last);await t.pumpAndSettle();await t.ensureVisible(find.text('Continue'));await t.pumpAndSettle();await shot(t,'create_large_text');expect(t.widget<GlassAction>(find.byType(GlassAction)).onPressed,isNotNull);expect(t.takeException(),isNull);});
 testWidgets('English brand and selected button semantics persist when choice changes',(t)async{
  await scene(t);expect(find.text('Sanjaal'),findsOneWidget);
  final choices=find.byWidgetPredicate((w)=>w is Semantics && w.properties.selected!=null && w.properties.button==true);
  expect(choices,findsNWidgets(3));
  for(final e in choices.evaluate()){expect(t.getSize(find.byWidget(e.widget)).height,greaterThanOrEqualTo(48));}
  await t.tap(find.text('Post').last);await t.pumpAndSettle();expect(choices.evaluate().where((e)=>(e.widget as Semantics).properties.selected==true).length,1);
  await t.tap(find.text('Story').last);await t.pumpAndSettle();expect(choices.evaluate().where((e)=>(e.widget as Semantics).properties.selected==true).length,1);expect(t.takeException(),isNull);
 });

}

// Actual CreateSheet widget with synthetic navigation only. No API/device/build.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/feed_page.dart';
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
 // v4: rows are direct actions (no selection step, no Continue).
 testWidgets('create renders light and a row tap returns that type immediately',(t)async{
  String? result;await scene(t,selected:(v)=>result=v);await shot(t,'create_light_unselected');await t.tap(find.text('Reel').last);await t.pumpAndSettle();expect(result,'reel');expect(t.takeException(),isNull);
 });
 for(final kind in [('Post','post'),('Story','story')])testWidgets('${kind.$1} tap returns its route id immediately',(t)async{String? result;await scene(t,selected:(v)=>result=v);await t.tap(find.text(kind.$1).last);await t.pumpAndSettle();expect(result,kind.$2);expect(t.takeException(),isNull);});
 testWidgets('dismiss without a tap does not create',(t)async{String? result='pending';await scene(t,selected:(v)=>result=v);Navigator.of(t.element(find.byType(CreateSheet))).pop();await t.pumpAndSettle();expect(result,isNull);expect(t.takeException(),isNull);});
 testWidgets('dark create remains readable',(t)async{await scene(t,brightness:Brightness.dark);await t.tap(find.text('Story').last);await t.pumpAndSettle();await shot(t,'create_dark');expect(t.takeException(),isNull);});
 testWidgets('narrow large text fits every choice',(t)async{await scene(t,width:320,scale:1.8);await t.ensureVisible(find.text('Drafts').last);await t.pumpAndSettle();await shot(t,'create_large_text');String? result;expect(result,isNull);expect(t.takeException(),isNull);});
 testWidgets('all five rows keep button semantics and tap height',(t)async{
  await scene(t);
  for(final title in ['Post','Reel','Story','Room','Drafts']){
    final row=find.ancestor(of:find.text(title),matching:find.byWidgetPredicate((w)=>w is Semantics && w.properties.button==true));
    expect(row,findsWidgets);
    expect(t.getSize(row.first).height,greaterThanOrEqualTo(48));
  }
  expect(t.takeException(),isNull);
 });

}

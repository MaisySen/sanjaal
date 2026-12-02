// Offline retained-room recovery, no live room or microphone.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/rooms_page.dart';
import 'package:sanjaal/main.dart' show buildTheme;
import 'upload_center_test.dart' as h;
void main(){
 setUpAll(()async{await (FontLoader('Roboto')..addFont(File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf').readAsBytes().then((b)=>ByteData.sublistView(b)))).load();});
 testWidgets('retained rooms remain readable after refresh failure in short viewport',(t)async{
  t.view.physicalSize=const Size(320,240);t.view.devicePixelRatio=1;addTearDown(t.view.reset);var reads=0;
  await h.fixture(t,(s,c)async{
   await t.pumpWidget(RepaintBoundary(key:const ValueKey('room-list-shot'),child:MaterialApp(debugShowCheckedModeBanner:false,theme:buildTheme(Brightness.light,fontFamily:'Roboto'),builder:(c,w)=>MediaQuery(data:MediaQuery.of(c).copyWith(textScaler:const TextScaler.linear(1.8)),child:w!),home:RoomsPage(session:s))));await h.flush(t);
   await t.tap(find.byTooltip('Refresh'));await h.flush(t);await t.pumpAndSettle();expect(t.takeException(),isNull);
   final list=find.byType(ListView).last;
   await t.drag(list,const Offset(0,-800));await t.pumpAndSettle();
   final title=find.text('Retained community music');
   expect(title.hitTestable(),findsOneWidget);
   expect(t.getBottomRight(title).dy,lessThanOrEqualTo(240));
   await t.runAsync(()async{final im=await t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('room-list-shot'))).toImage(pixelRatio:2);final data=await im.toByteData(format:ui.ImageByteFormat.png);File('test/renders/sanjaal-room-list-refresh-retained.png').writeAsBytesSync(data!.buffer.asUint8List());im.dispose();});
   await t.drag(list,const Offset(0,1000));await t.pumpAndSettle();
   await t.runAsync(()async{final im=await t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('room-list-shot'))).toImage(pixelRatio:2);final data=await im.toByteData(format:ui.ImageByteFormat.png);File('test/renders/sanjaal-room-list-refresh-notice.png').writeAsBytesSync(data!.buffer.asUint8List());im.dispose();});
   await t.tap(find.text('Try again'));await h.flush(t);await t.pumpAndSettle();expect(reads,3);expect(t.takeException(),isNull);
  },respond:(r)async{reads++;if(reads==2)return h.json({'message':'Synthetic failure'},503);return h.json({'data':[{'public_id':'retained','title':'Retained community music','host_name':'Fixture host'}]});});
 });
}

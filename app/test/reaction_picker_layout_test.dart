// Offline picker fixtures. No live reaction writes or device acceptance.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/reactions.dart';
import 'upload_center_test.dart' as h;
void main(){
 setUpAll(()async{for(final f in [('Roboto','${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf'),('FixtureEmoji','/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'),('FixtureSymbols','/usr/share/fonts/truetype/noto/NotoSansSymbols2-Regular.ttf')]){await (FontLoader(f.$1)..addFont(Future.value(ByteData.sublistView(File(f.$2).readAsBytesSync())))).load();}});
 testWidgets('repeated reaction long press opens one picker and one choice',(t)async{
  var writes=0;
  await h.fixture(t,(s,c)async{
   await t.pumpWidget(MaterialApp(home:Scaffold(body:ReactionButton(session:s,post:h.post('same')))));await h.flush(t);
   final target=find.descendant(of:find.byType(ReactionButton),matching:find.byWidgetPredicate((w)=>w is GestureDetector && w.onLongPress!=null));
   final open=t.widget<GestureDetector>(target).onLongPress!;open();open();await h.flush(t);
   expect(find.byType(BottomSheet,skipOffstage:false),findsOneWidget);
   await t.tap(find.descendant(of:find.byType(BottomSheet),matching:find.text(reactionEmoji['angry']!)));await h.flush(t);
   expect(writes,1);expect(find.byType(BottomSheet,skipOffstage:false),findsNothing);
   open();await h.flush(t);expect(find.byType(BottomSheet),findsOneWidget);
   await t.tapAt(const Offset(10,10));await h.flush(t);expect(writes,1);
   await t.pumpWidget(const SizedBox());await h.flush(t);expect(t.takeException(),isNull);
  },respond:(r)async{writes++;return h.json({'likes_count':1,'my_reaction':'angry'});});
 });
 for(final width in [240.0,320.0]) {for(final scale in [1.0,1.8]) {
 testWidgets('all reaction choices remain reachable at $width width scale=$scale',(t)async{
  t.view.physicalSize=Size(width,640);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
  var writes=0;
  await h.fixture(t,(s,c)async{
   await t.pumpWidget(RepaintBoundary(key:const ValueKey('reaction-shot'),child:MaterialApp(debugShowCheckedModeBanner:false,theme:ThemeData(fontFamily:'Roboto',fontFamilyFallback:['FixtureEmoji','FixtureSymbols']),builder:(c,w)=>MediaQuery(data:MediaQuery.of(c).copyWith(textScaler:TextScaler.linear(scale)),child:w!),home:Scaffold(body:Center(child:ReactionButton(session:s,post:{...h.post('same'),'my_reaction':'love','likes_count':2}))))));
   await h.flush(t);await t.longPress(find.byType(ReactionButton));await h.flush(t);
   expect(t.takeException(),isNull);
   final sheet=find.byType(BottomSheet);
   for(final k in reactionKinds){expect(find.descendant(of:sheet,matching:find.text(reactionEmoji[k]!)).hitTestable(),findsOneWidget);}
   await t.runAsync(()async{final im=await t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('reaction-shot'))).toImage(pixelRatio:2);final data=await im.toByteData(format:ui.ImageByteFormat.png);File('test/renders/sanjaal-reaction-picker-$width-$scale.png').writeAsBytesSync(data!.buffer.asUint8List());im.dispose();});
   await t.tap(find.descendant(of:sheet,matching:find.text(reactionEmoji['angry']!)));await h.flush(t);expect(writes,1);expect(find.byType(BottomSheet),findsNothing);expect(t.takeException(),isNull);
   await t.pumpWidget(const SizedBox());await h.flush(t);
  },respond:(r)async{writes++;return h.json({'likes_count':2,'my_reaction':'angry'});});
 });
 }
 }
}

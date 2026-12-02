// Synthetic local SDK futures. No network, rooms, microphone or device.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/rooms_page.dart';
import 'package:sanjaal/main.dart' show buildTheme;
import 'package:flutter_test/flutter_test.dart';
import 'package:sanjaal/room_publish.dart';

void main() {
  setUpAll(()async {
    await (FontLoader('Roboto')..addFont(File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf').readAsBytes().then((b)=>ByteData.sublistView(b)))).load();
  });
  testWidgets('unconfirmed room publish notice remains readable with retained draft',(t)async{
    t.view.physicalSize=const Size(320,640);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
    final chat=TextEditingController(text:'Keep this draft');final key=GlobalKey();
    await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner:false,theme:buildTheme(Brightness.light,fontFamily:'Roboto'),builder:(c,w)=>MediaQuery(data:MediaQuery.of(c).copyWith(textScaler:const TextScaler.linear(1.8)),child:w!),home:RepaintBoundary(key:key,child:RoomView(title:'Room',status:'Live',failed:false,isHost:false,speaker:false,muted:true,handUp:false,inRoom:1,hands:const {},stage:const [],messages:const [],chat:chat,publishNotice:'Could not confirm this room action. It may have reached others. No automatic retry was made.',onEnd:(){},onToggleMic:(){},onRaise:(){},onGift:(){},onAllow:(_,_) {},onDismissHand:(_){},onSend:(){}))));
    await t.pumpAndSettle();
    final notice=find.byKey(const ValueKey('room-publish-notice'));
    await t.ensureVisible(notice);await t.pumpAndSettle();
    expect(t.getTopLeft(notice).dy,greaterThanOrEqualTo(0));
    expect(t.getBottomRight(notice).dy,lessThan(t.getTopLeft(find.byType(TextField)).dy));
    expect(chat.text,'Keep this draft');expect(t.takeException(),isNull);
    await t.runAsync(()async{final img=await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio:2);final data=await img.toByteData(format:ui.ImageByteFormat.png);File('test/renders/sanjaal-room-publish-notice.png').writeAsBytesSync(data!.buffer.asUint8List());img.dispose();});
    await t.pumpWidget(const SizedBox());chat.dispose();
  });
  for (final fail in [false,true]) {
    test('one in flight action, no premature success or automatic retry fail=$fail',()async{
      final gate=RoomPublish();final pending=Completer<void>();
      var calls=0,accepted=0,unconfirmed=0,changes=0;
      Future<void> run()=>gate.attempt(isActive:()=>true,publish:(){calls++;return pending.future;},accepted:()=>accepted++,unconfirmed:()=>unconfirmed++,changed:()=>changes++);
      final first=run();await run();
      expect(gate.busy,isTrue);expect(calls,1);expect(accepted,0);expect(unconfirmed,0);
      if(fail){pending.completeError(StateError('Synthetic uncertain native publish'));}else{pending.complete();}
      await first;
      expect(accepted,fail?0:1);expect(unconfirmed,fail?1:0);expect(calls,1);expect(changes,2);expect(gate.busy,isFalse);
    });
    test('late result cannot mutate retired owner fail=$fail',()async{
      final gate=RoomPublish();final pending=Completer<void>();var active=true,results=0;
      final work=gate.attempt(isActive:()=>active,publish:()=>pending.future,accepted:()=>results++,unconfirmed:()=>results++,changed:(){});
      active=false;
      if(fail){pending.completeError(StateError('Synthetic failure'));}else{pending.complete();}
      await work;expect(results,0);expect(gate.busy,isFalse);
    });
  }
  test('inactive or synchronously rejected action cannot claim acceptance',()async{
    final gate=RoomPublish();var active=false,calls=0,accepted=0,unconfirmed=0;
    Future<void> run()=>gate.attempt(isActive:()=>active,publish:(){calls++;throw StateError('Disconnected before dispatch');},accepted:()=>accepted++,unconfirmed:()=>unconfirmed++,changed:(){});
    await run();expect(calls,0);active=true;await run();
    expect(calls,1);expect(accepted,0);expect(unconfirmed,1);expect(gate.busy,isFalse);
  });
  for(final receipt in [<String,dynamic>{'ok':false},<String,dynamic>{},null,{'ok':true}]){
    test('speaker packet requires an affirmative permission receipt $receipt',()async{
      var packets=0;
      final work=publishRoomSpeakerChange(isActive:()=>true,permission:()async=>receipt,packet:()async{packets++;});
      if(receipt?['ok']==true){await work;expect(packets,1);}else{await expectLater(work,throwsA(isA<FormatException>()));expect(packets,0);}
    });
  }
  test('speaker permission completion after route/session boundary does not publish',()async{
    var active=true,packets=0;final permission=Completer<dynamic>();
    final work=publishRoomSpeakerChange(isActive:()=>active,permission:()=>permission.future,packet:()async{packets++;});
    final checked=expectLater(work,throwsA(isA<StateError>()));
    active=false;permission.complete({'ok':true});await checked;expect(packets,0);
  });

}

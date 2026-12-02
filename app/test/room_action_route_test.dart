// Synthetic room token and backend. No native room, capture or network.
import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/rooms_page.dart';

class RouteSession extends Session {
  RouteSession(){user={'public_id':'me','username':'me'};}
  final join=Completer<dynamic>();
  final writes=<String>[];
  Completer<dynamic>? ending;
  @override Future<dynamic> call(String method,String path,{Map<String,dynamic>? body,Map<String,String>? query})async{
    if(path.endsWith('/join'))return join.future;
    writes.add('$method $path');
    if(path.endsWith('/end') && ending!=null)return ending!.future;
    return {};
  }
}
void main(){
  setUpAll(()async{await (FontLoader('Roboto')..addFont(File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf').readAsBytes().then((b)=>ByteData.sublistView(b)))).load();});
  setUp((){
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('livekit_client'),(call)async=>null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('FlutterWebRTC.Method'),(call)async=>null);
  });
  for(final scenario in ['covered','disposed','unverified host','retargeted room']){
    testWidgets('retained room end callback rejects $scenario',(t)async{
      final s=RouteSession();final nav=GlobalKey<NavigatorState>();
      if(scenario=='retargeted room'){t.view.physicalSize=const Size(320,640);t.view.devicePixelRatio=1;addTearDown(t.view.reset);}
      await t.pumpWidget(MaterialApp(navigatorKey:nav,home:RoomPage(session:s,roomId:'a')));
      await t.pump();
      final dynamic roomState=t.state(find.byType(RoomPage));
      final nativeRoom=roomState.room;
      if(scenario!='unverified host')roomState.isHost=true;
      final end=t.widget<RoomView>(find.byType(RoomView)).onEnd;
      if(scenario=='covered'){
        nav.currentState!.push(MaterialPageRoute<void>(builder:(_)=>const Scaffold(body:Text('Cover route'))));
        await t.pumpAndSettle();
      }
      if(scenario=='disposed')await t.pumpWidget(const SizedBox());
      if(scenario=='retargeted room'){
        // Keep the same MaterialApp/home position to reuse the room state.
        // Standard text size; large-text room failure layouts are separate.
        await t.pumpWidget(MaterialApp(navigatorKey:nav,theme:ThemeData(fontFamily:'Roboto'),home:RoomPage(session:s,roomId:'b')));await t.pumpAndSettle();

      }
      if(scenario=='retargeted room')expect(find.text('This room has changed. Close it and reopen the room.'),findsOneWidget);
      end();end();
      await t.pumpAndSettle();
      s.join.completeError(ApiError('Synthetic cancelled join',503));
      await t.pump();
      // Retained seeded-host actions cannot run off-route or after disposal;
      // no host-end authority while still awaiting initial room token either.
      expect(s.writes,isEmpty);
      if(scenario=='covered')expect(find.text('Cover route'),findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await t.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:100)));await t.pumpAndSettle();
      for(var i=0;i<5;i++){await t.pump(const Duration(seconds:11));}
      await t.runAsync(()async{await nativeRoom.dispose();await nativeRoom.engine.dispose();});
      await t.pump(const Duration(seconds:11));
      expect(t.takeException(),isNull);
    });
  }
  for(final outcome in ['false receipt','transport failure','covered success','confirmed success']){
    testWidgets('host end owns one attempt and reports $outcome',(t)async{
      final s=RouteSession()..ending=Completer<dynamic>();final nav=GlobalKey<NavigatorState>();
      await t.pumpWidget(MaterialApp(navigatorKey:nav,home:Builder(builder:(c)=>Scaffold(body:TextButton(onPressed:()=>Navigator.of(c).push(MaterialPageRoute<void>(builder:(_)=>RoomPage(session:s,roomId:'a'))),child:const Text('Open synthetic room'))))));
      await t.tap(find.text('Open synthetic room'));await t.pumpAndSettle();
      final dynamic state=t.state(find.byType(RoomPage));final nativeRoom=state.room;
      state.isHost=true;
      final end=t.widget<RoomView>(find.byType(RoomView)).onEnd;
      end();end();await t.pumpAndSettle();
      expect(s.writes,['POST /rooms/a/end']);
      if(outcome=='covered success'){
        nav.currentState!.push(MaterialPageRoute<void>(builder:(_)=>const Scaffold(body:Text('Cover during end'))));await t.pumpAndSettle();
      }
      if(outcome=='transport failure'){s.ending!.completeError(StateError('Synthetic lost end response'));}
      else{s.ending!.complete({'ended':outcome!='false receipt'});}
      await t.pumpAndSettle();
      if(outcome=='false receipt' || outcome=='transport failure'){
        expect(find.textContaining('Could not confirm that this room ended.'),findsOneWidget);
        expect(find.widgetWithText(FilledButton,'Back'),findsOneWidget);
        end();await t.pumpAndSettle();expect(s.writes.length,1);
      }else if(outcome=='covered success'){
        expect(find.text('Cover during end'),findsOneWidget);
        nav.currentState!.pop();await t.pumpAndSettle();
        expect(find.byType(RoomView),findsOneWidget);
        expect(find.text('This room has ended.'),findsOneWidget);
        expect(find.widgetWithText(FilledButton,'Back'),findsOneWidget);
      }else{expect(find.byType(RoomView),findsNothing);expect(find.text('Open synthetic room'),findsOneWidget);}
      s.join.completeError(ApiError('Synthetic join cancellation',503));await t.pump();
      await t.pumpWidget(const SizedBox());
      for(var i=0;i<5;i++){await t.pump(const Duration(seconds:11));}
      await t.runAsync(()async{await nativeRoom.dispose();await nativeRoom.engine.dispose();});await t.pump(const Duration(seconds:11));
      expect(t.takeException(),isNull);
    });
  }

}

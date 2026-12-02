// Local combined-source integration. Method channel and publishing are fake.
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/feed_page.dart';
import 'package:sanjaal/media_library_page.dart';
import 'package:sanjaal/capture_page.dart' show CreatorMedia;

class LocalPublishSession extends Session {
 int writes=0;List<UploadFile>? files;
 @override Future<Map<String,dynamic>> createPost(String body,{List<UploadFile> files=const [],bool reel=false,List<String>? pollOptions,String? intent})async{
  writes++;this.files=files;return {'public_id':'local-confirmed'};
 }
}
Future<void> flush(WidgetTester t)async{for(var i=0;i<4;i++){await t.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:25)));await t.pump(const Duration(milliseconds:200));}}
void main(){
 testWidgets('combined Compose gallery native-adapter platform limit recovers and explicit result boundary publishes once',(t)async{
  const channel=MethodChannel('com.fluttercandies/photo_manager');
  final calls=<String>[];var fileReads=0;
  final source=File('test/fixtures/ridge.png').absolute;
  final sourceBytes=source.readAsBytesSync();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel,(call)async{
   calls.add(call.method);
   switch(call.method){
    case 'requestPermissionExtend':return 3;
    case 'getAssetPathList':return {'data':[{'id':'recent','name':'Recents','isAll':true,'assetCount':2}]};
    case 'getAssetListPaged':return {'data':[for(final id in ['first','second']){'id':id,'type':1,'width':400,'height':600,'duration':0,'title':'$id.png'}]};
    case 'getThumb':return sourceBytes;
    case 'getFullFile':fileReads++;return source.path;
    default:throw StateError('Unexpected fixture boundary ${call.method}');
   }
  });
  addTearDown(()=>TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel,null));
  final session=LocalPublishSession()..user={'public_id':'a'};
  await t.pumpWidget(MaterialApp(home:Builder(builder:(c)=>Scaffold(body:TextButton(onPressed:()=>Navigator.of(c).push(MaterialPageRoute(builder:(_)=>ComposePage(session:session))),child:const Text('Compose fixture'))))));
  await t.tap(find.text('Compose fixture'));await flush(t);
  await t.tap(find.text('Photos'));await flush(t);expect(find.byType(MediaLibraryPage),findsOneWidget);expect(fileReads,0);expect(session.writes,0);
  expect(find.byKey(const ValueKey('first')),findsOneWidget,reason:calls.toString());
  await t.tap(find.text('Select'));await flush(t);
  await t.tap(find.byKey(const ValueKey('first')));await flush(t);await t.tap(find.text('Next (1/4)'));await flush(t);
  // photo_manager rejects Linux getFile before the mocked native channel.
  expect(fileReads,0);expect(find.text('That item is unavailable. Check your connection or choose another.'),findsOneWidget);expect(session.writes,0);
  await t.tap(find.byTooltip('Close'));await flush(t);expect(find.byType(MediaLibraryPage),findsNothing);expect(session.writes,0);
  await t.tap(find.text('Photos'));await flush(t);expect(find.byType(MediaLibraryPage),findsOneWidget);
  // Separate route-result boundary, not proof that the native adapter returned it.
  final normalized=await t.runAsync(()=>normalizeLibraryPhoto(sourceBytes));expect(normalized,isNotNull);
  Navigator.of(t.element(find.byType(MediaLibraryPage))).pop([CreatorMedia(normalized!,isVideo:false)]);await flush(t);
  expect(find.text('Change photos'),findsOneWidget);expect(session.writes,0);
  await t.tap(find.widgetWithText(FilledButton,'Post'));await flush(t);expect(session.writes,1);expect(session.files!.length,1);expect(session.files!.single.name,'selected-photo.png');expect(find.byType(ComposePage),findsNothing);expect(t.takeException(),isNull);
  expect(source.readAsBytesSync(),sourceBytes);expect(calls.where((v)=>v=='requestPermissionExtend').length,2);
  await t.pumpWidget(const SizedBox());await flush(t);
 });
}

// Secure-store mocks and synthetic messages, not Keychain/process-death proof.
import 'dart:io';
import 'dart:async';
import 'package:flutter_secure_storage/test/test_flutter_secure_storage_platform.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:sanjaal/ui.dart' show prefs,t_;
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/chat_draft_store.dart';
import 'chat_exit_continuity_test.dart' as fixture;
class FailingDraftStorage extends TestFlutterSecureStoragePlatform {
 FailingDraftStorage():super({});
 bool rejectWrite=false, rejectDelete=false, loseReadback=false;
 Completer<void>? holdWrite;
 @override Future<void> write({required String key,required String value,required Map<String,String> options})async{
  if(rejectWrite)throw StateError('Synthetic write failure');
  if(holdWrite!=null)await holdWrite!.future;
  await super.write(key:key,value:value,options:options);
 }
 @override Future<String?> read({required String key,required Map<String,String> options})async{
  if(loseReadback && data.isNotEmpty)throw StateError('Synthetic readback failure');
  return super.read(key:key,options:options);
 }
 @override Future<void> delete({required String key,required Map<String,String> options})async{
  if(rejectDelete)throw StateError('Synthetic delete failure');
  return super.delete(key:key,options:options);
 }
}
void main(){
 const store=ChatDraftStore();
 setUp((){FlutterSecureStorage.setMockInitialValues({});prefs.lang='en';});
 tearDown(()=>prefs.lang='en');
 test('text restores in a fresh store only for its owner and conversation',()async{
  final a=await store.save('me','chat','Private\nनमस्ते');
  expect((await const ChatDraftStore().read('me','chat'))!.text,a.text);
  expect(await store.read('other','chat'),isNull);expect(await store.read('me','other'),isNull);
 });
 test('existing text cannot be silently overwritten; stale delete preserves new text',()async{
  final a=await store.save('me','chat','First');
  await expectLater(store.save('me','chat','Other'),throwsStateError);
  final b=await store.save('me','chat','New',expectedRevision:a.revision);
  await expectLater(store.remove('me','chat',a.revision),throwsStateError);
  expect((await store.read('me','chat'))!.text,b.text);
 });
 test('empty and oversized drafts rejected without replacing existing copy',()async{
  await expectLater(store.save('me','chat',' '),throwsFormatException);
  await expectLater(store.save('me','chat','a'*4001),throwsFormatException);
  expect(await store.read('me','chat'),isNull);
 });
 test('parallel new saves never overwrite each other',()async{
  var wins=0,conflicts=0;
  await Future.wait(List.generate(5,(i)=>store.save('me','chat','$i').then<void>((_)=>wins++,onError:(Object e){expect(e,isStateError);conflicts++;})));
  expect(wins,1);expect(conflicts,4);
 });
 testWidgets('explicit save then fresh chat restore never sends and preserves saved copy',(t)async{
  var s=fixture.ExitSession();await fixture.open(t,s);
  await t.enterText(find.byType(TextField),'Unsent draft');await fixture.settle(t);
  await t.tap(find.byTooltip('Saved text'));await fixture.settle(t);await t.tap(find.text('Save text'));await fixture.settle(t);
  expect(find.text('Text saved on this device.'),findsOneWidget);expect((await store.read('me','chat'))!.text,'Unsent draft');expect(find.text('Unsent draft'),findsNothing);expect(s.sends,0);
  s.close();await t.pumpWidget(const SizedBox());await t.pump(const Duration(seconds:3));
  s=fixture.ExitSession();await fixture.open(t,s);await t.tap(find.byTooltip('Saved text'));await fixture.settle(t);
  expect(find.text('Unsent draft'),findsOneWidget);await t.tap(find.text('Copy to composer'));await fixture.settle(t);
  expect(find.text('Unsent draft'),findsOneWidget);expect((await store.read('me','chat'))!.text,'Unsent draft');expect(s.sends,0);
 });
 testWidgets('existing saved copy is not overwritten by another composer',(t)async{
  await store.save('me','chat','Saved original');final s=fixture.ExitSession();await fixture.open(t,s);
  await t.enterText(find.byType(TextField),'Next composer');await t.tap(find.byTooltip('Saved text'));await fixture.settle(t);
  expect(find.text('Save text'),findsNothing);expect(find.text('Copy to composer'),findsNothing);await t.tap(find.text('Cancel'));await fixture.settle(t);
  expect(find.text('Next composer'),findsOneWidget);expect((await store.read('me','chat'))!.text,'Saved original');expect(s.sends,0);
 });
 for(final language in ['en','ne'])for(final brightness in Brightness.values){
 testWidgets('saved text narrow large-text $language $brightness',(t)async{
  await t.runAsync(()async{for(final pair in [('Roboto','${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf'),('NotoDev','assets/fonts/NotoSansDevanagari.ttf')]){final font=FontLoader(pair.$1)..addFont(Future.value(ByteData.sublistView(File(pair.$2).readAsBytesSync())));await font.load();}});
  prefs.lang=language;
  t.view.physicalSize=const Size(960,1920);t.view.devicePixelRatio=3;addTearDown(t.view.reset);
  await store.save('me','chat','Synthetic unsent message');final s=fixture.ExitSession();await fixture.open(t,s,scale:1.8,brightness:brightness);
  await t.tap(find.byTooltip(t_('Saved text')));await fixture.settle(t);expect(t.takeException(),isNull);
  await t.drag(find.byType(AlertDialog),const Offset(0,-1500));await fixture.settle(t);
  expect(find.text('Synthetic unsent message').hitTestable(),findsOneWidget);
  await t.runAsync(()async{final b=find.byKey(const ValueKey('exit-shot')).evaluate().single.renderObject! as RenderRepaintBoundary;final image=await b.toImage(pixelRatio:2);final data=await image.toByteData(format:ui.ImageByteFormat.png);File('test/renders/sanjaal-chat-draft-${language}-${brightness.name}.png').writeAsBytesSync(data!.buffer.asUint8List());});
 });}
 for(final mode in ['write','readback']){
 testWidgets('$mode failure keeps composer and never sends',(t)async{
  final platform=FailingDraftStorage();FlutterSecureStoragePlatform.instance=platform;
  final s=fixture.ExitSession();await fixture.open(t,s);await t.enterText(find.byType(TextField),'Keep this text');
  await t.tap(find.byTooltip('Saved text'));await fixture.settle(t);
  platform.rejectWrite=mode=='write';platform.loseReadback=mode=='readback';
  await t.tap(find.text('Save text'));await fixture.settle(t);
  expect(find.text('Keep this text'),findsOneWidget);expect(s.sends,0);
  platform.loseReadback=false;
  expect((await store.read('me','chat'))?.text,mode=='write'?isNull:'Keep this text');
 });}
 testWidgets('delete failure retains saved copy',(t)async{
  final platform=FailingDraftStorage();FlutterSecureStoragePlatform.instance=platform;
  await store.save('me','chat','Preserved copy');final s=fixture.ExitSession();await fixture.open(t,s);
  await t.tap(find.byTooltip('Saved text'));await fixture.settle(t);platform.rejectDelete=true;
  await t.tap(find.text('Delete saved text'));await fixture.settle(t);
  expect((await store.read('me','chat'))!.text,'Preserved copy');expect(s.sends,0);
 });
 testWidgets('account change during held save cannot clear replacement view',(t)async{
  final platform=FailingDraftStorage();FlutterSecureStoragePlatform.instance=platform;
  final s=fixture.ExitSession();await fixture.open(t,s);await t.enterText(find.byType(TextField),'Old owner text');
  await t.tap(find.byTooltip('Saved text'));await fixture.settle(t);platform.holdWrite=Completer<void>();
  await t.tap(find.text('Save text'));await fixture.settle(t);s.epoch++;s.notifyListeners();await fixture.settle(t);
  platform.holdWrite!.complete();await fixture.settle(t);
  expect(find.text('Old owner text'),findsNothing);expect(await store.read('other','chat'),isNull);expect((await store.read('me','chat'))!.text,'Old owner text');expect(s.sends,0);
 });
 testWidgets('account retirement closes saved private text and cannot restore it',(t)async{
  await store.save('me','chat','Private saved text');final s=fixture.ExitSession();await fixture.open(t,s);
  await t.tap(find.byTooltip('Saved text'));await fixture.settle(t);expect(find.text('Private saved text'),findsOneWidget);
  s.epoch++;s.notifyListeners();await fixture.settle(t);expect(find.byType(AlertDialog),findsNothing);expect(find.text('Private saved text'),findsNothing);
  expect((await store.read('me','chat'))!.text,'Private saved text');expect(s.sends,0);
 });
 testWidgets('stale saved-text delete cannot erase replacement revision',(t)async{
  final old=await store.save('me','chat','Old saved text');final s=fixture.ExitSession();await fixture.open(t,s);
  await t.tap(find.byTooltip('Saved text'));await fixture.settle(t);
  await store.save('me','chat','New saved text',expectedRevision:old.revision);
  await t.tap(find.text('Delete saved text'));await fixture.settle(t);
  expect((await store.read('me','chat'))!.text,'New saved text');expect(s.sends,0);
 });
 testWidgets('failed delivery cannot be converted into a fresh saved text',(t)async{
  final s=fixture.ExitSession()..reject=true;await fixture.open(t,s);await t.enterText(find.byType(TextField),'Unknown delivery');await t.tap(find.byTooltip('Send message'));await fixture.settle(t);
  await fixture.settle(t);await t.tap(find.byTooltip('Saved text'),warnIfMissed:false);await fixture.settle(t);expect(find.byType(AlertDialog),findsNothing);expect(await store.read('me','chat'),isNull);expect(s.sends,1);
 });
}

// Corrupt thumbnail bytes from a fake device library, no hardware/media access.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/main.dart' show buildTheme;
import 'package:sanjaal/media_library_page.dart';
import 'package:sanjaal/ui.dart' show prefs,t_;
import 'capture_library_test.dart' show FakeLibrary;
class BrokenThumbnails extends FakeLibrary {
 BrokenThumbnails(this.failedFetch);final bool failedFetch;
 @override Future<Uint8List?> thumbnail(LibraryAsset asset)async{if(failedFetch)throw StateError('Fixture thumbnail failure');return Uint8List.fromList([1,2,3]);}
}
void main(){
 setUpAll(()async{for(final f in [('MaterialIcons','${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),('Roboto','${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf'),('NotoDev','assets/fonts/NotoSansDevanagari.ttf')]){await (FontLoader(f.$1)..addFont(Future.value(ByteData.sublistView(File(f.$2).readAsBytesSync())))).load();}});
 for(final failedFetch in [false,true]){for(final lang in ['en','ne']){
 testWidgets('corrupt thumbnails show fallback without breaking ordered selection $lang fetchFailure=$failedFetch',(t)async{
  prefs.lang=lang;addTearDown(()=>prefs.lang='en');t.view.physicalSize=const Size(320,640);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
  final library=BrokenThumbnails(failedFetch);final key=GlobalKey();
  await t.pumpWidget(RepaintBoundary(key:key,child:MaterialApp(debugShowCheckedModeBanner:false,theme:buildTheme(Brightness.dark,fontFamily:'Roboto',fontFamilyFallback:['NotoDev']),builder:(c,w)=>MediaQuery(data:MediaQuery.of(c).copyWith(textScaler:const TextScaler.linear(1.8)),child:w!),home:MediaLibraryPage(kind:CreatorKind.post,library:library))));
  await t.pumpAndSettle();expect(t.takeException(),isNull);
  await t.tap(find.text(t_('Select')));await t.pumpAndSettle();
  await t.tap(find.byKey(const ValueKey('a1')));await t.pumpAndSettle();
  expect(find.text('1'),findsOneWidget);expect(library.fileReads,0);expect(t.takeException(),isNull);
  await t.runAsync(()async{final image=await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio:2);final data=await image.toByteData(format:ui.ImageByteFormat.png);File('test/renders/library_thumbnail_$lang.png').writeAsBytesSync(data!.buffer.asUint8List());});
  await t.pumpWidget(const SizedBox());await t.pumpAndSettle();expect(t.takeException(),isNull);
 });}}
}

// Generated local image decode/encode only, not device library acceptance.
import 'dart:ui' as ui;
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanjaal/media_library_page.dart';
Future<Uint8List> image(int width,int height)async{
 final recorder=ui.PictureRecorder();final c=ui.Canvas(recorder);c.drawRect(ui.Rect.fromLTWH(0,0,width.toDouble(),height.toDouble()),ui.Paint()..shader=ui.Gradient.linear(ui.Offset.zero,ui.Offset(width.toDouble(),height.toDouble()),const [ui.Color(0xFF186E85),ui.Color(0xFFE6AC7B)]));
 final picture=recorder.endRecording();final image=await picture.toImage(width,height);
 final data=await image.toByteData(format:ui.ImageByteFormat.png);image.dispose();picture.dispose();return data!.buffer.asUint8List();
}
void main(){
 for(final size in [(320,2560),(2560,320),(1600,2400),(2400,1600),(300,500)]){
 test('normalizer bounds both axes and preserves aspect ${size.$1}x${size.$2}',()async{
  final source=await image(size.$1,size.$2);final selected=await normalizeLibraryPhoto(source);expect(selected,isNotNull);
  final bytes=await selected!.readAsBytes();
  File('test/renders/sanjaal-normalized-${size.$1}x${size.$2}.png').writeAsBytesSync(bytes);final codec=await ui.instantiateImageCodec(bytes);final frame=await codec.getNextFrame();
  final width=frame.image.width,height=frame.image.height;
  expect(width,lessThanOrEqualTo(1280));expect(height,lessThanOrEqualTo(1280));
  expect((width/height)-(size.$1/size.$2),closeTo(0,.01));
  if(size==(300,500))expect((width,height),size);
  expect(selected.name,'selected-photo.png');expect(selected.mimeType,'image/png');frame.image.dispose();codec.dispose();
 });}
}

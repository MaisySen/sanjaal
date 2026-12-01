// Local response timing only. No real search or performance measurements.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:sanjaal/main.dart' show buildTheme;
import 'package:sanjaal/ui.dart' show prefs,t_;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/search_page.dart';

class SearchFixture extends Session {
  SearchFixture() {
    user = {'public_id': 'reader', 'username': 'reader'};
  }
  final pending = <Completer<dynamic>>[];
  final queries = <String>[];
  @override
  Future<dynamic> call(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) {
    queries.add(query!['q']!);
    final c = Completer<dynamic>();
    pending.add(c);
    return c.future;
  }
}

void main() {
  for(final lang in ['en','ne']){for(final brightness in [Brightness.light,Brightness.dark]){
    testWidgets('pending query clear layout $lang ${brightness.name}',(t)async{
      prefs.lang=lang;addTearDown(()=>prefs.lang='en');
      for(final f in [('Roboto','${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf'),('NotoDev','assets/fonts/NotoSansDevanagari.ttf')]){await (FontLoader(f.$1)..addFont(Future.value(ByteData.sublistView(File(f.$2).readAsBytesSync())))).load();}
      t.view.physicalSize=const Size(320,640);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
      final session=SearchFixture(),key=GlobalKey();
      await t.pumpWidget(RepaintBoundary(key:key,child:MaterialApp(debugShowCheckedModeBanner:false,theme:buildTheme(brightness,fontFamily:'Roboto',fontFamilyFallback:['NotoDev']),builder:(c,w)=>MediaQuery(data:MediaQuery.of(c).copyWith(textScaler:const TextScaler.linear(1.8)),child:w!),home:SearchPage(session:session))));
      await t.enterText(find.byType(TextField),lang=='en'?'Community':'समुदाय');await t.pump(const Duration(milliseconds:400));
      await t.pump(const Duration(milliseconds:200));expect(find.byTooltip(t_('Clear search')).hitTestable(),findsOneWidget);expect(t.takeException(),isNull);
      await t.runAsync(()async{final image=await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio:2);final data=await image.toByteData(format:ui.ImageByteFormat.png);File('test/renders/search_pending_clear_${lang}_${brightness.name}.png').writeAsBytesSync(data!.buffer.asUint8List());});
      await t.tap(find.byTooltip(t_('Clear search')));await t.pump();session.pending.single.complete({'users':[],'hashtags':['retired']});await t.pump();expect(find.text('#retired'),findsNothing);
      await t.pumpWidget(const SizedBox());await t.pump();expect(t.takeException(),isNull);
    });
  }}
  testWidgets('clear remains available during a held search and retires its result',(t)async{
    final session=SearchFixture();await t.pumpWidget(MaterialApp(home:SearchPage(session:session)));
    await t.enterText(find.byType(TextField),'waiting');await t.pump(const Duration(milliseconds:400));
    expect(find.byTooltip('Clear search'),findsOneWidget);
    await t.tap(find.byTooltip('Clear search'));await t.pump();
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text,isEmpty);
    expect(find.byType(CircularProgressIndicator),findsNothing);
    session.pending.single.complete({'users':[],'hashtags':['old-query']});await t.pump();
    expect(find.text('#old-query'),findsNothing);
    await t.enterText(find.byType(TextField),'next');await t.pump(const Duration(milliseconds:400));
    expect(session.queries,['waiting','next']);session.pending.last.complete({'users':[],'hashtags':['next']});await t.pump();
    expect(find.text('#next'),findsOneWidget);await t.pumpWidget(const SizedBox());expect(t.takeException(),isNull);
  });
  testWidgets(
    'Search submit reuses current in-flight query but newer edits still run',
    (t) async {
      final session = SearchFixture();
      await t.pumpWidget(MaterialApp(home: SearchPage(session: session)));
      await t.enterText(find.byType(TextField), 'first');
      await t.pump(const Duration(milliseconds: 400));
      final submit = t.widget<TextField>(find.byType(TextField)).onSubmitted!;
      submit('first');
      submit('first');
      await t.pump();
      expect(session.queries, ['first']);
      await t.enterText(find.byType(TextField), 'second');
      await t.pump(const Duration(milliseconds: 400));
      expect(session.queries, ['first', 'second']);
      session.pending[0].complete({
        'users': [],
        'hashtags': ['stale'],
      });
      await t.pump();
      expect(find.text('#stale'), findsNothing);
      session.pending[1].complete({
        'users': [],
        'hashtags': ['current'],
      });
      await t.pump();
      expect(find.text('#current'), findsOneWidget);
      submit('second');
      await t.pump();
      expect(session.queries, ['first', 'second', 'second']);
      session.pending[2].complete({
        'users': [],
        'hashtags': ['current'],
      });
      await t.pump();
      await t.pumpWidget(const SizedBox());
    },
  );
}

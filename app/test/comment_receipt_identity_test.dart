// Synthetic confirmation only. No live comment write.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'comments_journey_test.dart' as h;

void main() {
  setUpAll(()async{for(final f in [('Roboto','${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf'),('MaterialIcons','${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),('NotoDev','assets/fonts/NotoSansDevanagari.ttf')]){await (FontLoader(f.$1)..addFont(Future.value(ByteData.sublistView(File(f.$2).readAsBytesSync())))).load();}});
  for(final brightness in [Brightness.light,Brightness.dark]) {
    testWidgets('unconfirmed parent receipt keeps recoverable reply ${brightness.name}',(t)async{
      t.view.physicalSize=const Size(320,640);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
      await h.fixture(t,(request)async=>request.method=='POST'?h.json({'comment':h.comment('wrong',parent:'other',body:'Wrong thread receipt')},201):h.json({'data':[h.comment('parent',author:'asha')],'next_cursor':null}),()async{
        await t.tap(find.widgetWithText(TextButton,'Reply').first);await h.flush(t);await t.enterText(find.byType(TextField),'Keep this reply');await h.send(t);
        await t.ensureVisible(find.text('This comment may already be posted.'));await t.pumpAndSettle();
        expect(find.text('Keep this reply'),findsOneWidget);expect(h.button(t,'Send comment').onPressed,isNull);expect(find.text('Wrong thread receipt'),findsNothing);expect(t.takeException(),isNull);
        await t.runAsync(()async{final image=await t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('comments-shot'))).toImage(pixelRatio:2);final data=await image.toByteData(format:ui.ImageByteFormat.png);Directory('test/renders').createSync(recursive:true);File('test/renders/comment_parent_${brightness.name}.png').writeAsBytesSync(data!.buffer.asUint8List());image.dispose();});
      },brightness:brightness,scale:1.4);
    });
  }

  for(final malformed in ['avatar','username']) {
    testWidgets('malformed confirmed comment author keeps draft unconfirmed $malformed',(t)async{
      await h.fixture(t,(r)async=>r.method=='POST'?h.json({'comment':{
        ...h.comment('invalid-author',body:'Keep my draft'),
        'author':{'public_id':'me','username':malformed=='username'?null:'me',if(malformed=='avatar')'avatar_url':42},
      }},201):h.json({'data':[],'next_cursor':null}),()async{
        await t.enterText(find.byType(TextField),'Keep my draft');await h.send(t);
        expect(t.takeException(),isNull);
        expect(t.widget<TextField>(find.byType(TextField)).controller!.text,'Keep my draft');
        expect(find.text('Comment posted.'),findsNothing);expect(find.text('This comment may already be posted.'),findsOneWidget);expect(h.button(t,'Send comment').onPressed,isNull);
      });
    });
  }
  testWidgets('matching trimmed body receipt confirms and clears draft',(t)async{
    await h.fixture(t,(r)async=>r.method=='POST'?h.json({'comment':h.comment('matching',body:'Submitted comment')},201):h.json({'data':[],'next_cursor':null}),()async{
      await t.enterText(find.byType(TextField),'  Submitted comment  ');await h.send(t);
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text,isEmpty);
      expect(find.text('Submitted comment'),findsOneWidget);expect(find.text('Comment posted.'),findsOneWidget);expect(t.takeException(),isNull);
    });
  });
  testWidgets('different body receipt cannot confirm or discard the submitted draft',(t)async{
    var writes=0;
    await h.fixture(t,(r)async{
      if(r.method=='POST'){writes++;return h.json({'comment':h.comment('other-body',body:'A different comment')},201);}
      return h.json({'data':[],'next_cursor':null});
    },()async{
      await t.enterText(find.byType(TextField),'  Keep this submitted comment  ');await h.send(t);
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text,'  Keep this submitted comment  ');
      expect(find.text('A different comment'),findsNothing);expect(find.text('Comment posted.'),findsNothing);
      expect(find.text('This comment may already be posted.'),findsOneWidget);expect(h.button(t,'Send comment').onPressed,isNull);expect(writes,1);expect(t.takeException(),isNull);
    });
  });
  for(final scenario in ['root-as-reply','reply-as-root','wrong-parent']) {
    testWidgets('mismatched comment parent keeps draft unconfirmed $scenario',(t)async{
      var writes=0;
      await h.fixture(t,(request)async{
        if(request.method=='POST'){
          writes++;
          return h.json({'comment':h.comment('unrelated',body:'Unexpected receipt',parent:scenario=='reply-as-root'?null:'other-parent')},201);
        }
        return h.json({'data':[h.comment('parent',author:'asha')],'next_cursor':null});
      },()async{
        if(scenario!='root-as-reply'){await t.tap(find.widgetWithText(TextButton,'Reply').first);await h.flush(t);}
        await t.enterText(find.byType(TextField),'Keep this draft');await h.send(t);
        expect(t.widget<TextField>(find.byType(TextField)).controller!.text,'Keep this draft');
        expect(find.text('Unexpected receipt'),findsNothing);expect(find.text('Comment posted.'),findsNothing);
        expect(find.text('This comment may already be posted.'),findsOneWidget);expect(h.button(t,'Send comment').onPressed,isNull);
        expect(writes,1);expect(t.takeException(),isNull);
      });
    });
  }
  testWidgets('another author receipt cannot clear or confirm my draft', (
    t,
  ) async {
    var writes = 0, reads = 0;
    await h.fixture(
      t,
      (r) async {
        if (r.method == 'POST') {
          writes++;
          if (writes > 1) {
            return h.json({
              'comment': h.comment('confirmed', body: 'New comment draft'),
            }, 201);
          }
          return h.json({
            'comment': h.comment(
              'unrelated',
              body: 'Other author receipt',
              author: 'other',
            ),
          }, 201);
        }
        reads++;
        return h.json({'data': [], 'next_cursor': null});
      },
      () async {
        await t.enterText(find.byType(TextField), 'Keep my comment');
        await h.send(t);
        expect(
          t.widget<TextField>(find.byType(TextField)).controller!.text,
          'Keep my comment',
        );
        expect(find.text('Other author receipt'), findsNothing);
        expect(find.text('Comment posted.'), findsNothing);
        expect(writes, 1);
        expect(h.button(t, 'Send comment').onPressed, isNull);
        await t.enterText(find.byType(TextField), 'New comment draft');
        await h.tap(t, 'Check comments');
        expect(reads, 2);
        expect(writes, 1);
        expect(find.text('New comment draft'), findsOneWidget);
        expect(h.button(t, 'Send comment').onPressed, isNull);
        await h.tap(t, 'New comment');
        await h.tap(t, 'Cancel');
        expect(h.button(t, 'Send comment').onPressed, isNull);
        await h.tap(t, 'New comment');
        await t.tap(find.widgetWithText(TextButton, 'New comment').last);
        await h.flush(t);
        await h.send(t);
        expect(writes, 2);
        expect(find.text('New comment draft'), findsOneWidget);
        expect(
          t.widget<TextField>(find.byType(TextField)).controller!.text,
          isEmpty,
        );
        expect(find.text('Comment posted.'), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );
  });
}

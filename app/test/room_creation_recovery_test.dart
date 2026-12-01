// Offline room creation recovery. No real room, token, audio or provider call.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:sanjaal/main.dart' show buildTheme;
import 'package:sanjaal/ui.dart' show prefs, t_;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/rooms_page.dart';

import 'upload_center_test.dart' as h;

void main() {
  setUpAll(() async {
    for (final font in [
      (
        'Roboto',
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
      ),
      (
        'MaterialIcons',
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ),
      ('NotoDev', 'assets/fonts/NotoSansDevanagari.ttf'),
    ]) {
      await (FontLoader(font.$1)..addFont(
            File(font.$2).readAsBytes().then((b) => ByteData.sublistView(b)),
          ))
          .load();
    }
  });
  testWidgets('room title dialog fits short keyboard viewport without creating a room',(t)async{
    t.view.physicalSize=const Size(320,320);t.view.devicePixelRatio=1;addTearDown(t.view.reset);var writes=0;
    await h.fixture(t,(s,c)async{
      await t.pumpWidget(RepaintBoundary(key:const ValueKey('room-title-shot'),child:MaterialApp(debugShowCheckedModeBanner:false,theme:buildTheme(Brightness.light,fontFamily:'Roboto'),builder:(c,w)=>MediaQuery(data:MediaQuery.of(c).copyWith(textScaler:const TextScaler.linear(1.8),viewInsets:const EdgeInsets.only(bottom:160)),child:w!),home:RoomsPage(session:s))));await h.flush(t);
      await t.tap(find.widgetWithText(FilledButton,'Go live').first);await t.pumpAndSettle();expect(t.takeException(),isNull);
      await t.enterText(find.byType(TextField),'Community music');await t.pumpAndSettle();
      final scroll=find.descendant(of:find.byType(Dialog),matching:find.byType(SingleChildScrollView)).first;
      await t.drag(scroll,const Offset(0,1000));await t.pumpAndSettle();
      Future<void> shot(String state)async{await t.runAsync(()async{final im=await t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('room-title-shot'))).toImage(pixelRatio:2);final data=await im.toByteData(format:ui.ImageByteFormat.png);File('test/renders/sanjaal-room-title-$state.png').writeAsBytesSync(data!.buffer.asUint8List());im.dispose();});}
      await shot('top');
      await t.drag(scroll,const Offset(0,-65));await t.pumpAndSettle();await shot('input');
      final cancel=find.text('Cancel');await t.ensureVisible(cancel);await t.pumpAndSettle();expect(cancel.hitTestable(),findsOneWidget);
      await t.runAsync(()async{final im=await t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('room-title-shot'))).toImage(pixelRatio:2);final data=await im.toByteData(format:ui.ImageByteFormat.png);File('test/renders/sanjaal-room-title-short.png').writeAsBytesSync(data!.buffer.asUint8List());im.dispose();});
      await t.tap(cancel);await t.pumpAndSettle();expect(writes,0);expect(find.byType(Dialog),findsNothing);expect(t.takeException(),isNull);
    },respond:(r)async{if(r.method=='POST')writes++;return h.json({'data':[]});});
  });
  for (final language in ['en', 'ne']) {
    testWidgets(
      'uncertain creation review readable $language narrow large text',
      (t) async {
        prefs.lang = language;
        addTearDown(() => prefs.lang = 'en');
        t.view.physicalSize = const Size(320, 640);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final key = GlobalKey();
        var reads = 0;
        await h.fixture(
          t,
          (s, _) async {
            await t.pumpWidget(
              RepaintBoundary(
                key: key,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: buildTheme(
                    language == 'en' ? Brightness.light : Brightness.dark,
                    fontFamily: 'Roboto',
                  ),
                  builder: (c, w) => MediaQuery(
                    data: MediaQuery.of(c)
                        .copyWith(textScaler: const TextScaler.linear(1.8)),
                    child: w!,
                  ),
                  home: RoomsPage(session: s),
                ),
              ),
            );
            await h.flush(t);
            await t.tap(find.widgetWithText(FilledButton, t_('Go live')).first);
            await t.pumpAndSettle();
            await t.enterText(find.byType(TextField), 'Community music');
            await t.pump();
            await t.tap(find.widgetWithText(FilledButton, t_('Start')));
            await t.pumpAndSettle();
            await h.flush(t);
            await t.tap(find.text(t_('Check rooms')));
            await h.flush(t);
            expect(reads, 2);
            expect(find.text('Community music'), findsOneWidget);
            expect(
              find.text(t_('Start another room')).hitTestable(),
              findsOneWidget,
            );
            expect(t.takeException(), isNull);
            await t.runAsync(() async {
              final image =
                  await (key.currentContext!.findRenderObject()!
                          as RenderRepaintBoundary)
                      .toImage(pixelRatio: 2);
              final data = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              File('test/renders/sanjaal-room-creation-$language.png')
                  .writeAsBytesSync(data!.buffer.asUint8List());
              image.dispose();
            });
          },
          respond: (r) async {
            if (r.method == 'POST') {
              return h.json({'message': 'Unavailable'}, 503);
            }
            reads++;
            return h.json({
              'data': reads > 1
                  ? [
                      {
                        'public_id': 'room',
                        'title': 'Community music',
                        'host_name': 'Fixture host',
                      },
                    ]
                  : [],
            });
          },
        );
      },
    );
  }
  for (final malformed in [false, true]) {
    testWidgets(
      'uncertain room creation requires review before a new attempt malformed=$malformed',
      (t) async {
        var writes = 0, reads = 0;
        await h.fixture(
          t,
          (s, _) async {
            await t.pumpWidget(MaterialApp(home: RoomsPage(session: s)));
            await h.flush(t);
            await t.tap(find.widgetWithText(FilledButton, 'Go live').first);
            await t.pumpAndSettle();
            await t.enterText(find.byType(TextField), 'Community music');
            await t.pump();
            await t.tap(find.widgetWithText(FilledButton, 'Start'));
            await t.pumpAndSettle();
            await h.flush(t);
            expect(writes, 1);
            expect(find.byType(RoomPage), findsNothing);
            expect(
              find.text(
                'This room may already be live. Check rooms before starting another.',
              ),
              findsOneWidget,
            );
            expect(
              find
                  .widgetWithText(FilledButton, 'Go live')
                  .evaluate()
                  .every((e) => (e.widget as FilledButton).onPressed == null),
              isTrue,
            );
            await t.tap(find.text('Check rooms'));
            await h.flush(t);
            expect(reads, greaterThanOrEqualTo(2));
            expect(writes, 1);
            await t.tap(find.text('Start another room'));
            await t.pumpAndSettle();
            expect(find.text('Start another room?'), findsOneWidget);
            await t.tap(find.text('Cancel'));
            await t.pumpAndSettle();
            expect(writes, 1);
            await t.tap(find.text('Start another room'));
            await t.pumpAndSettle();
            await t.tap(find.widgetWithText(FilledButton, 'Continue'));
            await t.pumpAndSettle();
            expect(
              t.widget<TextField>(find.byType(TextField)).controller!.text,
              'Community music',
            );
            expect(
              writes,
              1,
              reason: 'confirmation prepares only, never posts',
            );
            await t.tap(find.text('Cancel'));
            await t.pumpAndSettle();
            expect(t.takeException(), isNull);
          },
          respond: (r) async {
            if (r.method == 'POST') {
              writes++;
              return malformed
                  ? h.json({'room_id': 'unusable'})
                  : h.json({'message': 'Unavailable'}, 503);
            }
            reads++;
            return h.json({'data': []});
          },
        );
      },
    );
  }
  testWidgets(
    'rejected room title stays available for correction without uncertainty',
    (t) async {
      var writes = 0;
      await h.fixture(
        t,
        (s, _) async {
          await t.pumpWidget(MaterialApp(home: RoomsPage(session: s)));
          await h.flush(t);
          await t.tap(find.widgetWithText(FilledButton, 'Go live').first);
          await t.pumpAndSettle();
          await t.enterText(find.byType(TextField), 'Community music');
          await t.pump();
          await t.tap(find.widgetWithText(FilledButton, 'Start'));
          await t.pumpAndSettle();
          await h.flush(t);
          expect(find.byType(RoomPage), findsNothing);
          expect(find.text('Check rooms'), findsNothing);
          await t.tap(find.widgetWithText(FilledButton, 'Go live').first);
          await t.pumpAndSettle();
          expect(
            t.widget<TextField>(find.byType(TextField)).controller!.text,
            'Community music',
          );
          expect(writes, 1);
          await t.tap(find.text('Cancel'));
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
        },
        respond: (r) async {
          if (r.method == 'POST') {
            writes++;
            return h.json({'message': 'Choose a different title'}, 422);
          }
          return h.json({'data': []});
        },
      );
    },
  );
}

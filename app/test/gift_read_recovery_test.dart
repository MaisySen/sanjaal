// Synthetic gift catalogue reads only. No real coins, gifts or payments.
import 'dart:io';
import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:sanjaal/main.dart' show buildTheme;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/gifts.dart';

class GiftReadSession extends Session {
  GiftReadSession() {
    user = {'public_id': 'me', 'username': 'me'};
  }
  int reads = 0, writes = 0;
  bool fail = true;
  @override
  Future<dynamic> call(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    if (method != 'GET') {
      writes++;
      return {};
    }
    reads++;
    if (path == '/gifts') {
      return {
        'data': [
          {'key': 'rose', 'name': 'Rose', 'coins': 10},
        ],
      };
    }
    if (fail) throw ApiError('Synthetic read failure', 503);
    return {'balance': 20};
  }
}

class PendingGiftReadSession extends GiftReadSession {
 PendingGiftReadSession(this.stage);
 final String stage;
 final held=Completer<dynamic>();
 @override Future<dynamic> call(String method,String path,{Map<String,dynamic>? body,Map<String,String>? query})async{
  if(method=='GET' && path==stage){reads++;return held.future;}
  return super.call(method,path,body:body,query:query);
 }
}

void main() {
  setUpAll(() async {
    final loader = FontLoader('Roboto')
      ..addFont(
        File(
          '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
        ).readAsBytes().then((b) => ByteData.sublistView(b)),
      );
    await loader.load();
  });
  for(final stage in ['/gifts','/wallet'])for(final retire in [false,true])testWidgets('pending $stage completion cannot send or retry after close retire=$retire',(t)async{
    final s=PendingGiftReadSession(stage)..fail=false;var receipts=0;late BuildContext root;
    await t.pumpWidget(MaterialApp(home:Builder(builder:(c){root=c;return const Scaffold();})));
    showGiftSheet(root,s,'post','creator',onSent:(_)=>receipts++);await t.pump();await t.pump(const Duration(milliseconds:500));
    if(retire){s.user={'public_id':'other','username':'other'};s.notifyListeners();}else{Navigator.of(root).pop();}
    await t.pump();await t.pump(const Duration(milliseconds:500));s.held.complete(stage=='/gifts'?{'data':[{'key':'rose','name':'Rose','coins':10}]}:{'balance':20});await t.pump();await t.pump(const Duration(milliseconds:500));
    expect(s.writes,0);expect(s.reads,stage=='/gifts'?1:2);expect(receipts,0);expect(find.text('Rose'),findsNothing);expect(t.takeException(),isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
    'gift wallet read failure can retry without reopening or spending',
    (t) async {
      final s = GiftReadSession();
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        RepaintBoundary(
          key: const ValueKey('gift-shot'),
          child: MaterialApp(
            theme: buildTheme(Brightness.light, fontFamily: 'Roboto'),
            builder: (c, w) => MediaQuery(
              data: MediaQuery.of(c)
                  .copyWith(textScaler: const TextScaler.linear(1.8)),
              child: w!,
            ),
            home: Builder(
              builder: (c) => Scaffold(
                body: TextButton(
                  onPressed: () => showGiftSheet(c, s, 'post', 'creator'),
                  child: const Text('Open gift'),
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Open gift'));
      await t.pumpAndSettle();
      expect(find.text('Rose'), findsNothing);
      expect(find.text('Try again'), findsOneWidget);
      await t.ensureVisible(find.text('Try again'));
      await t.pumpAndSettle();
      await t.runAsync(() async {
        final image = await t
            .renderObject<RenderRepaintBoundary>(
              find.byKey(const ValueKey('gift-shot')),
            )
            .toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File('test/renders/sanjaal-gift-read-recovery.png')
            .writeAsBytesSync(bytes!.buffer.asUint8List());
        image.dispose();
      });
      s.fail = false;
      await t.ensureVisible(find.text('Try again'));
      await t.tap(find.text('Try again'));
      await t.pumpAndSettle();
      expect(find.text('Rose'), findsOneWidget);
      expect(find.text('Your balance: 20 coins'), findsOneWidget);
      await t.ensureVisible(find.text('Rose'));await t.pumpAndSettle();
      await t.runAsync(() async {
        final image=await t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('gift-shot'))).toImage(pixelRatio:2);
        final bytes=await image.toByteData(format:ui.ImageByteFormat.png);
        File('test/renders/sanjaal-gift-read-restored.png').writeAsBytesSync(bytes!.buffer.asUint8List());image.dispose();
      });
      expect(s.reads, 4);
      expect(find.textContaining('Gift sending is unavailable.'),findsOneWidget);
      final tile=find.ancestor(of:find.text('Rose'),matching:find.byType(InkWell));
      expect(t.widget<InkWell>(tile).onTap,isNull);
      expect(s.writes, 0);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 5));
    },
  );
  testWidgets('all gift destinations remain read only across stacked sheets and account changes',(t)async{
    final s=GiftReadSession()..fail=false;
    var receipts=0;
    late BuildContext root;
    await t.pumpWidget(MaterialApp(home:Builder(builder:(c){root=c;return const Scaffold();})));
    Future<void> open(String id,{String? path})async{
      showGiftSheet(root,s,id,id,path:path,onSent:(_)=>receipts++);
      await t.pumpAndSettle();
      final tile=find.ancestor(of:find.text('Rose').last,matching:find.byType(InkWell));
      expect(t.widget<InkWell>(tile).onTap,isNull);
      await t.tap(find.text('Rose').last);await t.pumpAndSettle();
      expect(s.writes,0);expect(receipts,0);
    }
    await open('post-a');
    await open('room-a',path:'/rooms/room-a/gifts');
    Navigator.of(root).pop();await t.pumpAndSettle();
    Navigator.of(root).pop();await t.pumpAndSettle();
    await open('reel-b');
    s.user={'public_id':'other','username':'other'};s.notifyListeners();await t.pumpAndSettle();
    expect(find.textContaining('another signed-in session'),findsOneWidget);
    expect(find.text('Rose'),findsNothing);
    Navigator.of(root).pop();await t.pumpAndSettle();
    await open('post-c');
    expect(s.writes,0);expect(receipts,0);expect(t.takeException(),isNull);
    await t.pumpWidget(const SizedBox());await t.pumpAndSettle();
  });

}

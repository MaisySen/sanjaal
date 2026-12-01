import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
// Synthetic inbox return/retry only, no message delivery or external account.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/chat_pages.dart';

class InboxFixture extends Session {
  InboxFixture() {
    user = {'public_id': 'reader', 'username': 'reader'};
  }
  bool fail = false;
  int reads = 0;
  @override
  Future<dynamic> call(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    if (path == '/stories') {
      // v4 StoriesBar read: outside inbox read accounting.
      return {'data': <dynamic>[]};
    }
    reads++;
    if (fail) throw ApiError('Inbox refresh failed.');
    return {
      'data': [
        {
          'public_id': 'chat',
          'title': 'Retained conversation',
          'type': 'direct',
          'last_message': null,
          'unread': 0,
        },
      ],
    };
  }
}

void main() {
  setUpAll(() async {
    final icons =
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
    await (FontLoader('MaterialIcons')..addFont(
          Future.value(ByteData.sublistView(File(icons).readAsBytesSync())),
        ))
        .load();
    final path =
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf';
    await (FontLoader('Roboto')..addFont(
          Future.value(ByteData.sublistView(File(path).readAsBytesSync())),
        ))
        .load();
  });
  testWidgets(
    'returning to Chats preserves inbox but explains failed reconciliation and retries',
    (t) async {
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final session = InboxFixture();
      final active = ValueNotifier(true);
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Roboto'),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(1.8)),
            child: RepaintBoundary(
              key: const ValueKey('inbox-capture'),
              child: child!,
            ),
          ),
          home: ValueListenableBuilder<bool>(
            valueListenable: active,
            builder: (_, value, _) =>
                ChatsPage(session: session, active: value),
          ),
        ),
      );
      await t.pumpAndSettle();
      active.value = false;
      await t.pump();
      session.fail = true;
      active.value = true;
      await t.pumpAndSettle();
      expect(find.text('Retained conversation'), findsOneWidget);
      expect(find.text('Could not refresh.'), findsOneWidget);
      await t.runAsync(() async {
        final image = await t
            .renderObject<RenderRepaintBoundary>(
              find.byKey(const ValueKey('inbox-capture')),
            )
            .toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('test/renders/sanjaal-inbox-return-error.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
      session.fail = false;
      final before = session.reads;
      await t.tap(find.text('Try again'));
      await t.pumpAndSettle();
      expect(session.reads, before + 1);
      expect(find.text('Could not refresh.'), findsNothing);
      await t.pumpWidget(const SizedBox());
      active.dispose();
    },
  );
}

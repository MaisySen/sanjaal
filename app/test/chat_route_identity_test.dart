// Synthetic routed conversation replacement. No real accounts or messages.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/chat_pages.dart';

class ThreadSession extends Session {
  ThreadSession() {
    user = {'public_id': 'me', 'username': 'me'};
  }
  final pending = Completer<dynamic>();
  final writes = <String>[];
  final reads = <String>[];
  @override
  Future<dynamic> call(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    if (method == 'GET') {
      reads.add(path);
      return pending.future;
    }
    writes.add(path);
    return {
      'message': {
        'public_id': 'sent',
        'client_id': body?['client_id'],
        'sender': user,
        'body': body?['body'] ?? '',
        'kind': 'text',
        'seq': 1,
      },
    };
  }
}

Future<void> flush(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 450));
  await t.pump();
}

void main() {
  for (final returnOriginal in [false, true]) {
    testWidgets(
      'conversation replacement permanently retires editor return=$returnOriginal',
      (t) async {
        final session = ThreadSession();
        final convo = ValueNotifier<String>('original');
        await t.pumpWidget(
          MaterialApp(
            home: ValueListenableBuilder<String>(
              valueListenable: convo,
              builder: (_, id, child) => ChatPage(
                key: const ValueKey('retained-chat'),
                session: session,
                convo: {'public_id': id, 'type': 'direct', 'title': id},
              ),
            ),
          ),
        );
        await flush(t);
        await t.enterText(find.byType(TextField), 'Original private draft');
        session.writes.clear();
        final oldSend = t
            .widget<IconButton>(
              find.byWidgetPredicate(
                (w) => w is IconButton && w.tooltip == 'Send message',
              ),
            )
            .onPressed!;
        convo.value = 'replacement';
        await flush(t);
        if (returnOriginal) {
          convo.value = 'original';
          await flush(t);
        }
        oldSend();
        await flush(t);
        session.pending.complete({
          'data': [
            {
              'public_id': 'old-message',
              'body': 'Late private content',
              'kind': 'text',
              'seq': 1,
              'sender': {'public_id': 'other', 'username': 'other'},
              'created_at': '2026-11-26T00:00:00Z',
            },
          ],
        });
        await flush(t);
        final writes = List.of(session.writes);
        final hasEditor = find.byType(TextField).evaluate().isNotEmpty;
        final hasLate = find.text('Late private content').evaluate().isNotEmpty;
        final hasDraft = find
            .text('Original private draft')
            .evaluate()
            .isNotEmpty;
        final retired = find
            .textContaining('another signed-in session')
            .evaluate()
            .isNotEmpty;
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 3));
        convo.dispose();
        expect(
          writes,
          isEmpty,
          reason: 'an old editor cannot send its draft to either replacement or reopened conversation',
        );
        expect(hasEditor, isFalse);
        expect(hasLate, isFalse);
        expect(hasDraft, isFalse);
        expect(retired, isTrue);
        expect(t.takeException(), isNull);
      },
    );
  }
  testWidgets('same conversation metadata update retains its editor', (
    t,
  ) async {
    final session = ThreadSession();
    final title = ValueNotifier<String>('Original title');
    await t.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder<String>(
          valueListenable: title,
          builder: (_, value, child) => ChatPage(
            key: const ValueKey('retained-chat'),
            session: session,
            convo: {'public_id': 'original', 'type': 'direct', 'title': value},
          ),
        ),
      ),
    );
    await flush(t);
    await t.enterText(find.byType(TextField), 'Retained draft');
    title.value = 'Updated title';
    await flush(t);
    expect(find.text('Updated title'), findsOneWidget);
    expect(find.text('Retained draft'), findsOneWidget);
    expect(session.writes.where((p) => p.endsWith('/messages')), isEmpty);
    await t.pumpWidget(const SizedBox());
    session.pending.complete({'data': []});
    await t.pump(const Duration(seconds: 3));
    title.dispose();
    expect(t.takeException(), isNull);
  });
}

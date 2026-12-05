// Offline delivery confirmation ownership only. No actual messages/accounts.
import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'chat_retry_test.dart' as h;
import 'chat_history_test.dart' as history;

void main() {
  for (final mismatch in ['sender', 'client', 'conversation']) {
    testWidgets('mismatched $mismatch receipt cannot confirm local send', (
      t,
    ) async {
      final held = Completer<http.Response>();
      var reads = 0, writes = 0;
      final requests = <Object?>[];
      await h.fixture(
        t,
        (r) async {
          if (r.method == 'GET') {
            return ++reads == 1 ? h.json({'data': []}) : held.future;
          }
          writes++;
          final body = jsonDecode(r.body);
          requests.add(body);
          if (writes > 1) {
            return h.json({
              'message': {
                ...h.message('confirmed', body['body'], cid: body['client_id']),
                'conversation_id': 'chat',
              },
            });
          }
          return h.json({
            'message': {
              ...h.message(
                'unrelated',
                'Unrelated receipt',
                cid: mismatch == 'client'
                    ? 'different-client'
                    : body['client_id'],
              ),
              if (mismatch == 'conversation')
                'conversation_id': 'different-thread',
              if (mismatch == 'sender')
                'sender': {'public_id': 'other', 'username': 'other'},
            },
          });
        },
        () async {
          await t.enterText(find.byType(TextField), 'My intended message');
          await t.tap(find.byTooltip('Send message'));
          await h.flush(t);
          expect(find.text('My intended message'), findsOneWidget);
          expect(find.text('Unrelated receipt'), findsNothing);
          expect(
            find.text('Delivery unconfirmed. Check before trying again.'),
            findsOneWidget,
          );
          expect(writes, 1);
          await t.enterText(find.byType(TextField), 'Newer composer');
          await t.tap(find.text('Delivery unconfirmed. Check before trying again.'));
          await h.flush(t);
          expect(writes, 2);
          expect(requests[1], requests[0]);
          expect(find.text('My intended message'), findsOneWidget);
          expect(find.text('Newer composer'), findsOneWidget);
          expect(
            find.text('Delivery unconfirmed. Check before trying again.'),
            findsNothing,
          );
          expect(find.text('Unrelated receipt'), findsNothing);
          held.complete(h.json({'data': []}));
        },
      );
    });
  }
  testWidgets('cross-conversation poll cannot acknowledge the local send', (
    t,
  ) async {
    final poll = Completer<http.Response>(), held = Completer<http.Response>();
    var reads = 0, writes = 0;
    String? cid;
    await h.fixture(
      t,
      (r) async {
        if (r.method == 'GET') {
          return ++reads == 1
              ? h.json({'data': []})
              : reads == 2
              ? poll.future
              : held.future;
        }
        writes++;
        cid = jsonDecode(r.body)['client_id'];
        return h.json({'message': 'Temporary fixture failure'}, 503);
      },
      () async {
        await t.enterText(find.byType(TextField), 'Keep my original');
        await t.tap(find.byTooltip('Send message'));
        await h.flush(t);
        poll.complete(
          h.json({
            'data': [
              {
                ...h.message('other-thread', 'Wrong conversation', cid: cid),
                'conversation_id': 'other',
              },
            ],
          }),
        );
        await h.flush(t);
        expect(find.text('Keep my original'), findsOneWidget);
        expect(find.text('Wrong conversation'), findsNothing);
        expect(
          find.text('Delivery unconfirmed. Check before trying again.'),
          findsOneWidget,
        );
        expect(writes, 1);
        held.complete(h.json({'data': []}));
      },
    );
  });
  testWidgets('wrong-thread earlier page retains history cursor and composer', (
    t,
  ) async {
    final held = Completer<http.Response>();
    final cursors = <String>[];
    await history.fixture(
      t,
      (r) async {
        final before = r.url.queryParameters['before_seq'];
        if (before != null) {
          cursors.add(before);
          return history.json({
            'data': cursors.length == 1
                ? [
                    {...history.msg(50), 'conversation_id': 'other'},
                  ]
                : [history.msg(50)],
          });
        }
        return r.url.queryParameters.containsKey('after_seq')
            ? held.future
            : history.json({'data': history.page(51, 100)});
      },
      () async {
        await history.top(t);
        await t.enterText(find.byType(TextField), 'History draft');
        await t.tap(find.text('Load earlier messages'));
        await history.flush(t);
        expect(
          find.text('Earlier messages could not be loaded.'),
          findsOneWidget,
        );
        expect(find.text('History draft'), findsOneWidget);
        await t.tap(find.text('Try again'));
        await history.flush(t);
        expect(cursors, ['51', '51']);
        await history.top(t);
        expect(find.text(history.msg(50)['body']), findsOneWidget);
        expect(find.text('History draft'), findsOneWidget);
        held.complete(history.json({'data': []}));
      },
    );
  });
}

// Actual inbox routes with synthetic transport, never real conversations.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/chat_pages.dart';

class NavigationSession extends Session {
  NavigationSession() {
    user = {'public_id': 'me', 'username': 'me'};
  }
  final alpha = Completer<dynamic>(), beta = Completer<dynamic>();
  final sends = <String>[];
  @override
  Future<dynamic> call(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    if (path == '/conversations')
      return {
        'data': [
          for (final id in ['alpha', 'beta'])
            {'public_id': id, 'type': 'direct', 'title': 'Thread $id'},
        ],
      };
    if (method == 'GET')
      return path.contains('/alpha/') ? alpha.future : beta.future;
    if (path.endsWith('/messages')) {
      sends.add(path);
      return {
        'message': {
          'public_id': 'confirmed',
          'body': body!['body'],
          'client_id': body['client_id'],
          'sender': user,
          'kind': 'text',
          'seq': 1,
          'created_at': '2026-11-26T00:00:00Z',
        },
      };
    }
    return {};
  }
}

Future<void> flush(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 450));
  await t.pump();
}

void main() {
  testWidgets(
    'actual inbox opens separate chat state and late alpha cannot leak into beta',
    (t) async {
      final s = NavigationSession();
      await t.pumpWidget(MaterialApp(home: ChatsPage(session: s)));
      await flush(t);
      await t.tap(find.text('Thread alpha'));
      await flush(t);
      final alphaState = t.state(find.byType(ChatPage));
      await t.enterText(find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == 'Message'), 'Private alpha draft');
      await flush(t);
      await t.pageBack();
      await flush(t);
      expect(find.text('Leave chat?'), findsOneWidget);
      await t.tap(find.text('Stay here'));
      await flush(t);
      expect(find.text('Private alpha draft'), findsOneWidget);
      await t.pageBack();
      await flush(t);
      await t.tap(find.text('Leave'));
      await flush(t);
      await t.pump(const Duration(seconds: 1));
      await flush(t);
      await t.tap(find.text('Thread beta'));
      await flush(t);
      expect(identical(t.state(find.byType(ChatPage)), alphaState), isFalse);
      expect(
        t.widget<TextField>(find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == 'Message')).controller!.text,
        isEmpty,
      );
      s.alpha.complete({
        'data': [
          {
            'public_id': 'alpha-secret',
            'body': 'Late alpha private reply',
            'sender': {'public_id': 'other', 'username': 'other'},
            'seq': 1,
            'kind': 'text',
            'created_at': '2026-11-26T00:00:00Z',
          },
        ],
      });
      await flush(t);
      expect(find.text('Late alpha private reply'), findsNothing);
      await t.enterText(find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == 'Message'), 'Explicit beta message');
      await t.tap(find.byTooltip('Send message'));
      await flush(t);
      expect(s.sends, ['/conversations/beta/messages']);
      expect(find.text('Private alpha draft'), findsNothing);
      await t.pumpWidget(const SizedBox());
      s.beta.complete({'data': []});
      await t.pump(const Duration(seconds: 15));
      expect(t.takeException(), isNull);
    },
  );
}

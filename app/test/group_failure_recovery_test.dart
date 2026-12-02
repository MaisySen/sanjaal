// Offline transport/decoding failures only. No real group changes.
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/chat_pages.dart';

import 'upload_center_test.dart' as h;

void main() {
  for (final operation in ['rename', 'add']) {
    for (final invalid in ['wrong-group', 'malformed']) {
      testWidgets(
        'group $operation rejects $invalid receipt without publishing',
        (t) async {
          var published = 0;
          await h.fixture(
            t,
            (s, _) async {
              await t.pumpWidget(
                MaterialApp(
                  home: GroupInfoPage(
                    session: s,
                    convo: {
                      'public_id': 'group',
                      'type': 'group',
                      'title': 'Original',
                      'my_role': 'owner',
                      'members': <Map<String, dynamic>>[],
                    },
                    onChanged: (_) => published++,
                  ),
                ),
              );
              await h.flush(t);
              await t.tap(
                find.text(
                  operation == 'rename' ? 'Rename group' : 'Add people',
                ),
              );
              await t.pumpAndSettle();
              await t.enterText(
                find.byType(TextField),
                operation == 'rename' ? 'Changed' : 'fixture',
              );
              await t.tap(
                find.widgetWithText(
                  FilledButton,
                  operation == 'rename' ? 'Save' : 'Add',
                ),
              );
              await h.flush(t);
              expect(t.takeException(), isNull);
              expect(published, 0);
              expect(find.text('Original'), findsOneWidget);
              expect(find.byType(SnackBar), findsOneWidget);
            },
            respond: (_) async => h.json({
              'conversation': {
                'public_id': invalid == 'wrong-group' ? 'other-group' : 'group',
                'title': operation == 'rename' && invalid == 'malformed'
                    ? 42
                    : 'Changed',
                'members': operation == 'add' && invalid == 'malformed'
                    ? [true]
                    : <Map<String, dynamic>>[],
              },
            }),
          );
        },
      );
    }
  }
  for (final operation in ['rename', 'add', 'leave']) {
    testWidgets('group $operation malformed response stays retryable', (
      t,
    ) async {
      var requests = 0;
      await h.fixture(
        t,
        (s, _) async {
          await t.pumpWidget(
            MaterialApp(
              home: GroupInfoPage(
                session: s,
                convo: {
                  'public_id': 'group',
                  'type': 'group',
                  'title': 'Original',
                  'my_role': 'owner',
                  'members': <Map<String, dynamic>>[],
                },
              ),
            ),
          );
          await h.flush(t);
          Future<void> submit() async {
            await t.tap(
              find.text(
                operation == 'rename'
                    ? 'Rename group'
                    : operation == 'add'
                    ? 'Add people'
                    : 'Leave group',
              ),
            );
            await t.pumpAndSettle();
            if (operation != 'leave') {
              await t.enterText(
                find.byType(TextField),
                operation == 'rename' ? 'Changed' : 'fixture',
              );
            }
            await t.tap(
              find.descendant(
                of: find.byType(AlertDialog),
                matching: find.text(
                  operation == 'rename'
                      ? 'Save'
                      : operation == 'add'
                      ? 'Add'
                      : 'Leave',
                ),
              ),
            );
            await h.flush(t);
          }

          await submit();
          expect(t.takeException(), isNull);
          expect(find.text('Original'), findsOneWidget);
          expect(find.byType(SnackBar), findsOneWidget);
          await submit();
          expect(requests, 2);
          expect(t.takeException(), isNull);
        },
        respond: (_) async {
          requests++;
          return http.Response('not-json', 200);
        },
      );
    });
  }
}

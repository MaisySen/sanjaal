// Synthetic audience pagination recovery, no live audience changes.
import 'package:flutter_test/flutter_test.dart';

import 'story_audience_test.dart' as h;

Map<String, dynamic> member(String name) => {
  'user': {'public_id': name, 'username': name},
  'revision': 0,
  'close_friend': true,
  'hide_story': false,
};
void main() {
  testWidgets(
    'page-three failure retries same cursor and retains prior two pages',
    (t) async {
      final cursors = <String?>[];
      var failed = false;
      await h.fixture(
        t,
        (r) async {
          final cursor = r.url.queryParameters['cursor'];
          cursors.add(cursor);
          if (cursor == 'page-three' && !failed) {
            failed = true;
            return h.json({'message': 'Synthetic temporary failure'}, 503);
          }
          return h.json({
            'data': [
              member(
                cursor == null
                    ? 'first_member'
                    : cursor == 'page-two'
                    ? 'second_member'
                    : 'third_member',
              ),
            ],
            'next_cursor': cursor == null
                ? 'page-two'
                : cursor == 'page-two'
                ? 'page-three'
                : null,
          });
        },
        (s) async {
          Future<void> tap(String text) async {
            await t.ensureVisible(find.text(text));
            await t.tap(find.text(text));
            await h.flush(t);
          }

          await tap('Load more');
          expect(find.text('@first_member'), findsOneWidget);
          expect(find.text('@second_member'), findsOneWidget);
          await tap('Load more');
          expect(find.text('@second_member'), findsOneWidget);
          await tap('Try again');
          expect(cursors, [null, 'page-two', 'page-three', 'page-three']);
          expect(find.text('@first_member'), findsOneWidget);
          expect(find.text('@second_member'), findsOneWidget);
          expect(find.text('@third_member'), findsOneWidget);
          expect(find.text('Load more'), findsNothing);
          expect(find.text('Try again'), findsNothing);
          expect(t.takeException(), isNull);
        },
      );
    },
  );
}

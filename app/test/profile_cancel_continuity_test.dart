// Offline profile route continuity, not backend/device performance proof.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/feed_page.dart';
import 'package:sanjaal/profile_pages.dart';

class ProfileFixture extends Session {
  ProfileFixture({this.withPost = false}) {
    user = {'public_id': 'reader', 'username': 'reader', 'name': 'Reader'};
  }
  final bool withPost;
  int profileReads = 0, postReads = 0;
  @override
  Future<dynamic> call(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    if (path.startsWith('/users/')) {
      profileReads++;
      return {
        'user': {...user!, 'posts_count': 0},
      };
    }
    postReads++;
    return {
      'data': withPost
          ? [
              {
                'public_id': 'p1',
                'kind': 'post',
                'body': 'Grid post',
                'media': [],
                'author': {'public_id': 'reader', 'username': 'reader', 'name': 'Reader'},
              },
            ]
          : [],
      'next_cursor': null,
    };
  }
}

void main() {
  for (final field in ['username']) {
    testWidgets(
      'confirmed $field edit still refreshes profile and grid after return',
      (t) async {
        final session = ProfileFixture();
        await t.pumpWidget(MaterialApp(home: MePage(session: session)));
        await t.pumpAndSettle();
        final reads = (session.profileReads, session.postReads);
        await t.tap(find.text('Edit profile'));
        await t.pumpAndSettle();
        session.user = {...session.user!, field: 'Updated value'};
        // Username needs an actual identity-label change to exercise reconciliation.
        if (field == 'username') {
          session.user = {...session.user!, 'username': 'newreader'};
        }
        session.notifyListeners();
        await t.pageBack();
        await t.pumpAndSettle();
        expect(session.profileReads, reads.$1 + 1);
        expect(session.postReads, greaterThan(reads.$2));
        expect(find.byType(EditProfilePage), findsNothing);
        await t.pumpWidget(const SizedBox());
      },
    );
  }
  for (final field in ['name', 'bio']) {
    // Changed assertion (was: name/bio edit refreshes profile and grid). Name
    // and bio are shown from session.user and no grid item displays them; only
    // the username keys the profile read and post query.
    testWidgets('confirmed $field edit retains profile and grid without refetch', (t) async {
      final session = ProfileFixture(withPost: true);
      await t.pumpWidget(MaterialApp(home: MePage(session: session)));
      await t.pumpAndSettle();
      final grid = t.element(find.byType(FeedList));
      final reads = (session.profileReads, session.postReads);
      await t.tap(find.text('Edit profile'));
      await t.pumpAndSettle();
      session.user = {...session.user!, field: 'Updated value'};
      session.notifyListeners();
      await t.pageBack();
      await t.pumpAndSettle();
      expect((session.profileReads, session.postReads), reads);
      expect(identical(t.element(find.byType(FeedList)), grid), isTrue);
      expect(find.byType(EditProfilePage), findsNothing);
      expect(find.text('Updated value'), findsWidgets);
      expect(find.text('Grid post'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  }
  testWidgets(
    'opening and cancelling unchanged profile editor retains loaded profile/grid',
    (t) async {
      final session = ProfileFixture();
      await t.pumpWidget(MaterialApp(home: MePage(session: session)));
      await t.pumpAndSettle();
      final reads = (session.profileReads, session.postReads);
      await t.tap(find.text('Edit profile'));
      await t.pumpAndSettle();
      expect(find.byType(EditProfilePage), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      expect((session.profileReads, session.postReads), reads);
      expect(find.text('@reader'), findsWidgets);
      await t.pumpWidget(const SizedBox());
    },
  );
}

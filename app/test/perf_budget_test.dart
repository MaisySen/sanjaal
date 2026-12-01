// Performance budgets as executable before/after evidence (Bidur's proof-by-measurement ask).
// Measured on the reviewed baseline candidate 2026-12-01 (numbers in the batch report):
// cold start = 3 reads; five-tab round trip adds one read per first-visited tab and zero on return;
// feed filter switch = 1 read; returning to Chats = 1 quiet reconcile that keeps the list visible.
import 'dart:async';
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'reference_journey_test.dart' as j;
import 'comments_journey_test.dart' as cj;

int _c(List<Uri> reads, String path, [Map<String, String>? q]) =>
    reads.where((u) => u.path.endsWith(path) && (q == null || q.entries.every((e) => u.queryParameters[e.key] == e.value))).length;

void main() {
  testWidgets('request budgets: cold start, tab round trip, filter switch, quiet reconcile', (t) async {
    await j.fixture(t, (s, reads) async {
      // Cold start into a ready Home: feed + stories + unread summary, nothing else.
      expect(_c(reads, '/posts'), 1, reason: 'cold start fetches the For-you feed once');
      expect(_c(reads, '/stories'), 1);
      expect(_c(reads, '/notifications/summary'), 1);
      expect(reads.length, 3, reason: 'cold start is 3 reads total');

      // First visit to each tab reads once; returning to a visited tab reads nothing.
      for (final tab in ['Reels', 'Chats', 'Wallet', 'Me', 'Home']) { await j.select(t, tab); }
      int home() => reads.where((u) => u.path.endsWith('/posts') && u.queryParameters['kind'] == 'post' && u.queryParameters['username'] == null && u.queryParameters['scope'] == null).length;
      expect(home(), 1, reason: 'Home feed is not refetched on tab return');
      expect(_c(reads, '/posts', {'kind': 'reel'}), 1, reason: 'Reels fetched once');
      expect(_c(reads, '/conversations'), 1, reason: 'Chats fetched once on first visit');
      expect(_c(reads, '/wallet'), 1, reason: 'Wallet fetched once on first visit');
      expect(_c(reads, '/users/fixture'), 1, reason: 'Me profile fetched once');

      // Feed filter switch fetches only the new scope; switching back does not refetch.
      await j.select(t, 'Home');
      await t.tap(find.text('Following')); await j.flush(t);
      await t.tap(find.text('For you')); await j.flush(t);
      expect(_c(reads, '/posts', {'scope': 'following'}), 1);
      expect(home(), 1, reason: 'no Home refetch after the filter round trip');

      // Returning to Chats reconciles once in the background and keeps the list on screen.
      final before = _c(reads, '/conversations');
      await j.select(t, 'Me'); await j.select(t, 'Chats');
      expect(_c(reads, '/conversations'), before + 1, reason: 'one quiet reconcile on Chats return');
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('comments reopen renders the cached page instantly while refreshing', (t) async {
    var calls = 0;
    final second = Completer<http.Response>();
    await cj.fixture(t, (r) async {
      calls++;
      if (calls == 1) return cj.json({'data': [cj.comment('a')], 'next_cursor': null, 'can_comment': true});
      return second.future;
    }, () async {
      expect(find.text('Comment a'), findsOneWidget);
      await t.tap(find.byTooltip('Close comments')); await cj.flush(t);
      await t.tap(find.text('Open fixture'));
      await t.pump(); await t.pump(const Duration(milliseconds: 50));
      expect(find.text('Comment a'), findsOneWidget, reason: 'cached row is visible before the refresh responds');
      expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'no spinner over cached comments');
      second.complete(cj.json({'data': [cj.comment('a')], 'next_cursor': null, 'can_comment': true}));
      await cj.flush(t);
      expect(find.text('Comment a'), findsOneWidget, reason: 'refresh replaces, never duplicates');
      expect(calls, 2, reason: 'reopen still refreshes in the background');
      expect(t.takeException(), isNull);
    });
  });
}

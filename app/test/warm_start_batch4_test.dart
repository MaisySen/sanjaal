// 0.5.17 warm-start batch 4: a member profile renders its last-seen header
// instantly on open and revalidates in the background. The snapshot is
// viewer-scoped, age-capped, size-capped and wiped on sign-out. Snapshot data
// can paint but never act: follow/message/block stay disabled until the live
// read verifies the profile.
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/profile_pages.dart';
import 'package:sanjaal/profile_snapshot.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'upload_center_test.dart' as h;

Map<String, dynamic> _profile(String username, String name) => {
      'public_id': 'pid-$username',
      'username': username,
      'name': name,
      'bio': '',
      'posts_count': 3,
      'followers_count': 10,
      'following_count': 5,
    };

class _ProfileSession extends Session {
  _ProfileSession(this.gate) {
    user = {'public_id': 'reader', 'username': 'reader'};
  }
  final Completer<Map<String, dynamic>> gate;
  int reads = 0;
  @override
  Future<dynamic> call(String method, String path, {Map<String, dynamic>? body, Map<String, String>? query}) async {
    if (path == '/users/warmuser') {
      reads++;
      return gate.future;
    }
    return {'data': <dynamic>[], 'next_cursor': null};
  }
}

void main() {
  setUpAll(() async {
    final icons = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
    await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(File(icons).readAsBytesSync())))).load();
    final roboto = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf';
    await (FontLoader('Roboto')..addFont(Future.value(ByteData.sublistView(File(roboto).readAsBytesSync())))).load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ProfileSnapshot.enabled = true;
  });
  tearDown(() async {
    await ProfileSnapshot.wipe();
    ProfileSnapshot.enabled = false;
  });

  testWidgets('profile store: save then peek returns the profile only for its viewer and username', (t) async {
    await ProfileSnapshot.save('me', 'alice', _profile('alice', 'Alice A'));
    await ProfileSnapshot.save('me', 'bob', _profile('bob', 'Bob B'));
    expect(ProfileSnapshot.peek('me', 'alice')!['name'], 'Alice A');
    expect(ProfileSnapshot.peek('me', 'bob')!['name'], 'Bob B');
    expect(ProfileSnapshot.peek('me', 'carol'), isNull);
    expect(ProfileSnapshot.peek('someone-else', 'alice'), isNull, reason: 'another viewer never sees these profiles');
    expect(ProfileSnapshot.peek(null, 'alice'), isNull);
  });

  testWidgets('profile store: entries older than maxAge are not shown', (t) async {
    await ProfileSnapshot.save('me', 'old', _profile('old', 'Old'), at: DateTime.now().subtract(const Duration(hours: 25)));
    expect(ProfileSnapshot.peek('me', 'old'), isNull);
  });

  testWidgets('profile store: survives a relaunch through prime()', (t) async {
    await ProfileSnapshot.save('me', 'kept', _profile('kept', 'Kept'));
    await ProfileSnapshot.wipeMemoryForTest();
    expect(ProfileSnapshot.peek('me', 'kept'), isNull, reason: 'memory alone must not be the source after relaunch');
    await ProfileSnapshot.prime();
    expect(ProfileSnapshot.peek('me', 'kept')!['name'], 'Kept');
  });

  testWidgets('profile store: trims to the cap and skips a profile over the byte budget', (t) async {
    for (var i = 0; i < ProfileSnapshot.maxProfiles + 4; i++) {
      await ProfileSnapshot.save('me', 'u$i', _profile('u$i', 'User $i'));
    }
    expect(ProfileSnapshot.peek('me', 'u0'), isNull, reason: 'oldest trimmed past the cap');
    expect(ProfileSnapshot.peek('me', 'u${ProfileSnapshot.maxProfiles + 3}'), isNotNull);
    final huge = _profile('huge', 'Huge')..['bio'] = 'x' * (ProfileSnapshot.maxBytes + 100);
    await ProfileSnapshot.save('me', 'huge', huge);
    expect(ProfileSnapshot.peek('me', 'huge'), isNull, reason: 'over-budget profile is skipped, not stored incomplete');
  });

  testWidgets('profile open renders the snapshot instantly, gates actions, and revalidates in the background', (t) async {
    final gate = Completer<Map<String, dynamic>>();
    final s = _ProfileSession(gate);
    await ProfileSnapshot.save('reader', 'warmuser', _profile('warmuser', 'Warm Person'));
    await t.pumpWidget(MaterialApp(theme: ThemeData(fontFamily: 'Roboto'), home: UserProfilePage(session: s, username: 'warmuser')));
    await t.pump();
    expect(find.text('Warm Person'), findsOneWidget, reason: 'snapshot header visible before the network answers');
    expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'no spinner over the warm header');
    expect(t.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Message')).onPressed, isNull,
        reason: 'snapshot data can paint but never act');
    gate.complete({'user': _profile('warmuser', 'Live Person')});
    await h.flush(t);
    expect(find.text('Live Person'), findsOneWidget);
    expect(find.text('Warm Person'), findsNothing, reason: 'the live profile replaces the snapshot');
    expect(t.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Message')).onPressed, isNotNull,
        reason: 'actions unlock only after the live read verifies the profile');
    expect(s.reads, greaterThan(0), reason: 'every open still revalidates');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump();
  });

  testWidgets('another account gets no warm profile', (t) async {
    final gate = Completer<Map<String, dynamic>>();
    final s = _ProfileSession(gate);
    await ProfileSnapshot.save('someone-else', 'warmuser', _profile('warmuser', 'Warm Person'));
    await t.pumpWidget(MaterialApp(theme: ThemeData(fontFamily: 'Roboto'), home: UserProfilePage(session: s, username: 'warmuser')));
    await t.pump();
    expect(find.text('Warm Person'), findsNothing);
    gate.complete({'user': _profile('warmuser', 'Live Person')});
    await h.flush(t);
    expect(find.text('Live Person'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump();
  });

  testWidgets('a successful profile read becomes the next cold start snapshot', (t) async {
    final gate = Completer<Map<String, dynamic>>()..complete({'user': _profile('warmuser', 'Served Person')});
    final s = _ProfileSession(gate);
    await t.pumpWidget(MaterialApp(theme: ThemeData(fontFamily: 'Roboto'), home: UserProfilePage(session: s, username: 'warmuser')));
    await h.flush(t);
    expect(find.text('Served Person'), findsOneWidget);
    expect(ProfileSnapshot.peek('reader', 'warmuser')!['name'], 'Served Person');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump();
  });

  test('sign-out wipes the profile snapshot', () async {
    final s = Session(unregisterPush: (_) async {});
    await http.runWithClient(() async {
      await s.login('fixture', 'fixture');
      await ProfileSnapshot.save('me', 'warm', _profile('warm', 'Warm'));
      expect(ProfileSnapshot.peek('me', 'warm'), isNotNull);
      await s.logout();
      expect(ProfileSnapshot.peek('me', 'warm'), isNull, reason: 'sign-out hands no profiles to the next account');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('profile_snapshot_v1'), isNull);
    }, () => MockClient((r) async {
      if (r.url.path.endsWith('/oauth/token')) return h.json({'access_token': 'fixture', 'refresh_token': 'grant', 'expires_in': 3600});
      if (r.url.path.endsWith('/auth/me')) return h.json({'user': {'public_id': 'me', 'username': 'fixture'}});
      return h.json({'data': []});
    }));
  });
}

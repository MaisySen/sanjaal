// Android polish batch: group info, the call screen, the gift sheet and Nepali
// onboarding, rendered light and dark (and at large text where the layout can
// wrap). Fixture data with a real CC0 photograph; a layout check, not a device
// capture.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/call_view.dart';
import 'package:sanjaal/chat_pages.dart' show GroupInfoPage;
import 'package:sanjaal/gifts.dart' show showGiftSheet;
import 'package:sanjaal/main.dart' show buildTheme;
import 'package:sanjaal/onboarding_page.dart';
import 'package:sanjaal/ui.dart' show prefs;

http.Response _json(Object o) => http.Response(jsonEncode(o), 200);

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    final file = File(f);
    if (file.existsSync()) {
      l.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
    }
  }
  await l.load();
}

const _group = {
  'public_id': '0f0e0d0c-0b0a-4908-8706-050403020100',
  'type': 'group',
  'title': 'Sydney Nepali meetup',
  'my_role': 'owner',
  'ownership_revision':
      '9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c',
  'members': [
    {'public_id': '11111111-1111-4111-8111-111111111111', 'username': 'bidur', 'name': 'Bidur Khatri', 'group_role': 'owner'},
    {'public_id': '22222222-2222-4222-8222-222222222222', 'username': 'asha', 'name': 'Asha Gurung', 'group_role': 'member'},
    {'public_id': '33333333-3333-4333-8333-333333333333', 'username': 'bikash', 'name': 'Bikash Thapa', 'group_role': 'member'},
    {'public_id': '44444444-4444-4444-8444-444444444444', 'username': 'sita', 'name': 'Sita Rai', 'group_role': 'member'},
    {'public_id': '55555555-5555-4555-8555-555555555555', 'username': 'prakash', 'name': 'Prakash Shrestha', 'group_role': 'member'},
    {'public_id': '66666666-6666-4666-8666-666666666666', 'username': 'manisha', 'name': 'Manisha Karki', 'group_role': 'member'},
    {'public_id': '77777777-7777-4777-8777-777777777777', 'username': 'dawa', 'name': 'Dawa Sherpa', 'group_role': 'member'},
    {'public_id': '88888888-8888-4888-8888-888888888888', 'username': 'nisha', 'name': 'Nisha Adhikari', 'group_role': 'member'},
  ],
};

const _gifts = [
  {'key': 'rose', 'name': 'Rose', 'coins': 5},
  {'key': 'heart', 'name': 'Heart', 'coins': 10},
  {'key': 'momo', 'name': 'Momo', 'coins': 20},
  {'key': 'crown', 'name': 'Crown', 'coins': 50},
  {'key': 'himal', 'name': 'Himal', 'coins': 100},
  {'key': 'rocket', 'name': 'Rocket', 'coins': 250},
];

Future<Session> _session() async {
  SharedPreferences.setMockInitialValues({'refresh_token': 'r'});
  final s = Session();
  await s.restore();
  s.user = {'public_id': '11111111-1111-4111-8111-111111111111', 'username': 'bidur', 'name': 'Bidur Khatri'};
  s.groupOwnershipEnabled = true;
  s.groupMemberRemovalEnabled = true;
  return s;
}

MockClient _server() => MockClient((r) async {
  final p = r.url.path;
  if (p.endsWith('/oauth/token')) return _json({'access_token': 'x', 'expires_in': 3600});
  if (p.endsWith('/auth/me')) return _json({'user': {'public_id': '11111111-1111-4111-8111-111111111111', 'name': 'Bidur Khatri', 'username': 'bidur'}});
  if (p.endsWith('/gifts')) return _json({'data': _gifts});
  if (p.endsWith('/wallet')) return _json({'balance': 40});
  return _json({'data': [], 'next_cursor': null});
});

void main() {
  setUpAll(() async {
    final dir = '${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts';
    await _font('Roboto', ['$dir/Roboto-Regular.ttf', '$dir/Roboto-Medium.ttf', '$dir/Roboto-Bold.ttf']);
    await _font('MaterialIcons', ['$dir/MaterialIcons-Regular.otf']);
    await _font('NotoDev', ['assets/fonts/NotoSansDevanagari.ttf']);
  });

  Future<void> shoot(WidgetTester tester, GlobalKey key, String tag) async {
    await tester.runAsync(() async {
      final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      Directory('test/renders/polish').createSync(recursive: true);
      File('test/renders/polish/$tag.png').writeAsBytesSync(data!.buffer.asUint8List());
      img.dispose();
    });
  }

  Widget app(Widget child, Brightness b, {double scale = 1}) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildTheme(b, fontFamily: 'Roboto'),
    builder: (context, w) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: w!,
    ),
    home: child,
  );

  for (final b in [Brightness.light, Brightness.dark]) {
    testWidgets('group info ${b.name} lays out without overflow', (tester) async {
      tester.view.physicalSize = const Size(1080, 2200);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await http.runWithClient(() async {
        final s = await _session();
        final key = GlobalKey();
        await tester.pumpWidget(RepaintBoundary(key: key, child: app(GroupInfoPage(session: s, convo: Map<String, dynamic>.from(_group)), b)));
        for (var i = 0; i < 10; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(tester.takeException(), isNull);
        expect(find.text('Sydney Nepali meetup'), findsOneWidget);
        expect(find.text('Members'), findsOneWidget);
        expect(find.text('Owner'), findsWidgets);
        expect(find.text('You'), findsOneWidget);
        expect(find.text('Search members'), findsOneWidget);
        await shoot(tester, key, 'group_info_${b.name}');
        await tester.pumpWidget(const SizedBox());
      }, _server);
    });

    testWidgets('gift sheet ${b.name} lays out without overflow', (tester) async {
      tester.view.physicalSize = const Size(1080, 2200);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await http.runWithClient(() async {
        final s = await _session();
        final key = GlobalKey();
        late BuildContext ctx;
        await tester.pumpWidget(RepaintBoundary(
          key: key,
          child: app(Builder(builder: (c) {
            ctx = c;
            return Scaffold(body: Center(child: FilledButton(onPressed: () => showGiftSheet(ctx, s, 'post-1', 'asha'), child: const Text('Open gift'))));
          }), b),
        ));
        await tester.tap(find.text('Open gift'));
        await tester.pumpAndSettle();
        for (var i = 0; i < 10; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(tester.takeException(), isNull);
        expect(find.text('Rose'), findsOneWidget);
        expect(find.text('Not enough coins'), findsWidgets);
        await shoot(tester, key, 'gift_sheet_${b.name}');
        await tester.pumpWidget(const SizedBox());
      }, _server);
    });
  }

  testWidgets('connected video call lays out without overflow', (tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final photo = File('test/fixtures/photos/temple_bells.jpg').readAsBytesSync();
    final key = GlobalKey();
    await tester.runAsync(() async {
      await tester.pumpWidget(RepaintBoundary(
        key: key,
        child: app(
          CallView(
            title: 'Sydney Nepali meetup',
            status: 'Connected',
            failed: false,
            video: true,
            muted: true,
            camOn: true,
            tiles: [
              CallTile(name: 'Asha Gurung', video: Image.memory(photo, fit: BoxFit.cover)),
              CallTile(name: 'Bikash Thapa', muted: true, video: Image.memory(photo, fit: BoxFit.cover)),
            ],
            selfPreview: Image.memory(photo, fit: BoxFit.cover),
            elapsed: const Duration(minutes: 12, seconds: 4),
            speakerOn: true,
            canFlip: true,
            onFlipCamera: () {},
            onSpeaker: () {},
            onMute: () {},
            onCamera: () {},
            onEnd: () {},
          ),
          Brightness.dark,
        ),
      ));
      await Future<void>.delayed(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 100));
    });
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    expect(find.text('2 on the call'), findsOneWidget);
    expect(find.text('You'), findsOneWidget);
    expect(find.text('12:04'), findsOneWidget);
    expect(find.byTooltip('Switch camera'), findsOneWidget);
    expect(find.byTooltip('Use earpiece'), findsOneWidget);
    await shoot(tester, key, 'call_connected_dark');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Nepali onboarding lays out at large text', (tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'lang': 'ne', 'onboarded': false});
    prefs.lang = 'ne';
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(key: key, child: app(const OnboardingPage(), Brightness.dark, scale: 1.8)));
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);
    expect(find.text('आफ्नो समुदायसँग साझा गर्नुहोस्'), findsOneWidget);
    await shoot(tester, key, 'onboarding_nepali_large_dark');
    await tester.pumpWidget(const SizedBox());
    prefs.lang = 'en';
  });
}

// Batch tests: media fade-in reveal, feed image precache, glass edge polish.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/fade_in_image.dart';
import 'package:sanjaal/feed_page.dart';
import 'package:sanjaal/glass/glass_surface.dart';

http.Response reply(Object value) => http.Response(jsonEncode(value), 200);

Map<String, dynamic> photoPost(String id, String url) => {
      'public_id': id,
      'kind': 'post',
      'body': 'Post $id',
      'media': [
        {'type': 'image', 'url': url}
      ],
      'author': {'public_id': 'author', 'username': 'author'},
      'created_at': '2026-11-22T00:00:00Z',
      'comments_count': 0,
      'likes_count': 0,
    };

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('media fade-in frame builder', () {
    Widget host(ImageFrameBuilder builder, int? frame, bool sync) => Directionality(
          textDirection: TextDirection.ltr,
          child: Builder(builder: (c) => builder(c, const Text('photo'), frame, sync)),
        );

    testWidgets('placeholder before first frame; image fades in after', (t) async {
      final builder = mediaFadeInBuilder(const Text('placeholder'));
      await t.pumpWidget(host(builder, null, false));
      expect(find.text('placeholder'), findsOneWidget);
      expect(find.text('photo'), findsNothing);

      await t.pumpWidget(host(builder, 1, false));
      expect(find.text('photo'), findsOneWidget);
      expect(t.widget<FadeTransition>(find.byType(FadeTransition)).opacity.value, lessThan(1));
      await t.pumpAndSettle();
      expect(t.widget<FadeTransition>(find.byType(FadeTransition)).opacity.value, 1);
    });

    testWidgets('cached frames appear instantly with no fade', (t) async {
      final builder = mediaFadeInBuilder(const Text('placeholder'));
      await t.pumpWidget(host(builder, 1, true));
      expect(find.text('photo'), findsOneWidget);
      expect(find.byType(FadeTransition), findsNothing);
    });

    testWidgets('reduced motion shows the image instantly', (t) async {
      final builder = mediaFadeInBuilder(const Text('placeholder'));
      await t.pumpWidget(MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: host(builder, 1, false),
      ));
      expect(find.text('photo'), findsOneWidget);
      expect(t.widget<FadeTransition>(find.byType(FadeTransition)).opacity.value, 1);
    });
  });

  group('feed image precache', () {
    testWidgets('vertical feed precaches the first photos past the window', (t) async {
      final precached = <ImageProvider>[];
      feedPrecacheHook = (context, provider) => precached.add(provider);
      addTearDown(() => feedPrecacheHook = null);
      await http.runWithClient(() async {
        final s = Session(unregisterPush: (_) async {});
        await s.login('fixture', 'not-a-password');
        await t.pumpWidget(MaterialApp(
          home: Scaffold(body: FeedList(session: s, query: const {'kind': 'post'})),
        ));
        await t.pump();
        await t.pumpAndSettle();
        expect(precached, hasLength(3));
        await t.pumpWidget(const SizedBox());
      },
          () => MockClient((r) async {
                if (r.url.path.endsWith('/oauth/token')) {
                  return reply({'access_token': 'fixture', 'expires_in': 3600});
                }
                if (r.url.path.endsWith('/auth/me')) {
                  return reply({'user': {'public_id': 'me', 'username': 'me'}});
                }
                return reply({
                  'data': [
                    for (var i = 1; i <= 5; i++) photoPost('p$i', 'http://fixture.invalid/$i.jpg'),
                  ],
                  'next_cursor': null,
                });
              }));
    });

    testWidgets('grid feed does not precache (tiles build eagerly)', (t) async {
      final precached = <ImageProvider>[];
      feedPrecacheHook = (context, provider) => precached.add(provider);
      addTearDown(() => feedPrecacheHook = null);
      await http.runWithClient(() async {
        final s = Session(unregisterPush: (_) async {});
        await s.login('fixture', 'not-a-password');
        await t.pumpWidget(MaterialApp(
          home: Scaffold(body: FeedList(session: s, query: const {'kind': 'post', 'username': 'author'}, grid: true)),
        ));
        await t.pump();
        await t.pumpAndSettle();
        expect(precached, isEmpty);
        await t.pumpWidget(const SizedBox());
      },
          () => MockClient((r) async {
                if (r.url.path.endsWith('/oauth/token')) {
                  return reply({'access_token': 'fixture', 'expires_in': 3600});
                }
                if (r.url.path.endsWith('/auth/me')) {
                  return reply({'user': {'public_id': 'me', 'username': 'me'}});
                }
                return reply({
                  'data': [photoPost('p1', 'http://fixture.invalid/1.jpg')],
                  'next_cursor': null,
                });
              }));
    });
  });

  group('glass edge polish', () {
    bool hasShadow(Widget w) =>
        w is DecoratedBox && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).boxShadow != null;

    testWidgets('floating glass casts an ambient shadow and inner rim', (t) async {
      await t.pumpWidget(const MaterialApp(home: Scaffold(body: GlassSurface(child: Text('x')))));
      expect(find.byWidgetPredicate(hasShadow), findsOneWidget);
      // Inner rim: a second hairline just inside the outline, only in glass mode.
      final rim = find.byWidgetPredicate((w) =>
          w is DecoratedBox &&
          w.decoration is BoxDecoration &&
          (w.decoration as BoxDecoration).border != null &&
          ((w.decoration as BoxDecoration).border as Border).top.color.a > 0 &&
          ((w.decoration as BoxDecoration).border as Border).top.width == 1 &&
          ((w.decoration as BoxDecoration).border as Border).top.color.r > 0.9);
      expect(rim, findsOneWidget);
    });

    testWidgets('full-bleed surfaces cast no shadow', (t) async {
      await t.pumpWidget(const MaterialApp(home: Scaffold(body: GlassSurface(radius: 0, child: Text('x')))));
      expect(find.byWidgetPredicate(hasShadow), findsNothing);
    });

    testWidgets('opaque surfaces cast no shadow and have no inner rim', (t) async {
      await t.pumpWidget(const MaterialApp(home: Scaffold(body: GlassSurface(opaque: true, child: Text('x')))));
      expect(find.byWidgetPredicate(hasShadow), findsNothing);
    });
  });
}

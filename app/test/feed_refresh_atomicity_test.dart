// Offline response contract. No backend or device performance proof.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:sanjaal/main.dart' show buildTheme;
import 'package:sanjaal/ui.dart' show prefs, t_;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/feed_page.dart';

class FeedFixture extends Session {
  FeedFixture() {
    user = {'public_id': 'reader', 'username': 'reader'};
  }
  bool malformed = false;
  int reads = 0;
  Map<String, dynamic>? badPost;
  @override
  Future<dynamic> call(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    reads++;
    return {
      'data': badPost != null
          ? [badPost!]
          : malformed
          ? <Map<String, dynamic>>[]
          : [post()],
      'next_cursor': malformed ? 42 : null,
    };
  }

  @override
  Future<dynamic> takeHome(String part) async => null;
}

Map<String, dynamic> post() => {
  'public_id': 'retained-post',
  'kind': 'post',
  'body': 'Retained feed item',
  'media': <Map<String, dynamic>>[],
  'author': {'public_id': 'writer', 'username': 'writer'},
  'likes_count': 0,
  'comments_count': 0,
};

class PagingFixture extends Session {
  PagingFixture() {
    user = {'public_id': 'reader', 'username': 'reader'};
  }
  bool fail = true;
  final queries = <Map<String, String>>[];
  @override
  Future<dynamic> takeHome(String part) async => null;
  @override
  Future<dynamic> call(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    queries.add(Map<String, String>.from(query ?? {}));
    if (query?['cursor'] != null && fail) throw ApiError('Paging failed.');
    return {
      'data': [
        {...post(), 'public_id': query?['cursor'] == null ? 'first' : 'second'},
      ],
      'next_cursor': query?['cursor'] == null ? 'page-two' : null,
    };
  }
}

class ScrollingFeedFixture extends PagingFixture {
 @override Future<dynamic> call(String method,String path,{Map<String,dynamic>? body,Map<String,String>? query})async{
  final result=await super.call(method,path,body:body,query:query) as Map;
  if(query?['cursor']==null)result['data']=[for(var i=0;i<24;i++){...post(),'public_id':'first-$i'}];
  return result;
 }
}
void main() {
  setUpAll(() async {
    for (final font in [
      (
        'Roboto',
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
      ),
      (
        'MaterialIcons',
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ),
      ('NotoDev', 'assets/fonts/NotoSansDevanagari.ttf'),
    ]) {
      await (FontLoader(font.$1)..addFont(
            File(font.$2).readAsBytes().then((b) => ByteData.sublistView(b)),
          ))
          .load();
    }
  });
  for (final language in ['en', 'ne']) {
    testWidgets('immersive recovery readable narrow large text $language', (
      t,
    ) async {
      prefs.lang = language;
      addTearDown(() => prefs.lang = 'en');
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final session = FeedFixture(),
          key = GlobalKey<FeedListState>(),
          boundary = GlobalKey();
      await t.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildTheme(
              language == 'en' ? Brightness.light : Brightness.dark,
              fontFamily: 'Roboto',
            ),
            builder: (c, w) => MediaQuery(
              data: MediaQuery.of(c)
                  .copyWith(textScaler: const TextScaler.linear(1.8)),
              child: w!,
            ),
            home: Scaffold(
              body: FeedList(
                key: key,
                session: session,
                immersive: true,
                query: const {'kind': 'post'},
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      session.malformed = true;
      await key.currentState!.load(refresh: true);
      await t.pumpAndSettle();
      expect(find.text(t_('Try again')).hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.runAsync(() async {
        final image =
            await (boundary.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: 2);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('test/renders/sanjaal-immersive-retry-$language.png')
            .writeAsBytesSync(data!.buffer.asUint8List());
        image.dispose();
      });
      await t.pumpWidget(const SizedBox());
    });
  }
  for (final bad in [
    {
      'author': {'public_id': 'writer', 'username': 'writer', 'avatar_url': 42},
    },
    {
      'media': [
        {'type': 'image', 'url': 42},
      ],
    },
    {'author': null},
    {'media': true},
    {
      'media': [true],
    },
  ]) {
    testWidgets('malformed nested feed refresh preserves useful content $bad', (
      t,
    ) async {
      final session = FeedFixture();
      final key = GlobalKey<FeedListState>();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FeedList(
              key: key,
              session: session,
              query: const {'kind': 'post'},
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      session.badPost = {...post(), 'public_id': 'bad-post', ...bad};
      await key.currentState!.load(refresh: true);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(key.currentState!.error, isNotNull);
      expect(key.currentState!.posts.single['public_id'], 'retained-post');
      session.badPost = null;
      await key.currentState!.load(refresh: true);
      await t.pumpAndSettle();
      expect(key.currentState!.error, isNull);
      await t.pumpWidget(const SizedBox());
    });
  }
  testWidgets('immersive feed refresh failure retains page and exposes retry', (
    t,
  ) async {
    final session = FeedFixture();
    final key = GlobalKey<FeedListState>();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FeedList(
            key: key,
            session: session,
            immersive: true,
            query: const {'kind': 'post'},
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    session.malformed = true;
    await key.currentState!.load(refresh: true);
    await t.pumpAndSettle();
    expect(find.text('Retained feed item'), findsOneWidget);
    expect(find.text('Could not refresh.'), findsOneWidget);
    session.malformed = false;
    final reads = session.reads;
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    expect(session.reads, reads + 1);
    expect(key.currentState!.error, isNull);
    expect(find.text('Could not refresh.'), findsNothing);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets(
    'immersive pagination failure retries same cursor without losing current page',
    (t) async {
      final session = PagingFixture();
      final key = GlobalKey<FeedListState>();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FeedList(
              key: key,
              session: session,
              immersive: true,
              query: const {'kind': 'post'},
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await key.currentState!.load();
      await t.pumpAndSettle();
      expect(key.currentState!.posts.single['public_id'], 'first');
      expect(find.text('Could not load more.'), findsOneWidget);
      session.fail = false;
      await t.tap(find.text('Try again'));
      await t.pumpAndSettle();
      expect(session.queries.last['cursor'], 'page-two');
      expect(key.currentState!.posts.length, 2);
      expect(key.currentState!.pager.page, 0);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets('failed feed grid pagination waits for explicit retry while scrolling',(t)async{
    final session=ScrollingFeedFixture();final key=GlobalKey<FeedListState>();
    await t.pumpWidget(MaterialApp(home:Scaffold(body:FeedList(key:key,session:session,grid:true,query:const {'username':'writer'}))));await t.pumpAndSettle();
    await t.drag(find.byType(CustomScrollView),const Offset(0,-3500));await t.pumpAndSettle();final count=session.queries.length;expect(count,greaterThan(1));expect(key.currentState!.error,isNotNull);
    await t.drag(find.byType(CustomScrollView),const Offset(0,80));await t.pumpAndSettle();await t.drag(find.byType(CustomScrollView),const Offset(0,-80));await t.pumpAndSettle();expect(session.queries.length,count);
    session.fail=false;await t.ensureVisible(find.text('Paging failed.'));await t.tap(find.text('Paging failed.'));await t.pumpAndSettle();expect(session.queries.length,count+1);expect(session.queries.last['cursor'],'page-two');expect(key.currentState!.posts.length,25);expect(t.takeException(),isNull);await t.pumpWidget(const SizedBox());
  });
  testWidgets('grid pagination retry keeps cursor and loaded first page', (
    t,
  ) async {
    final session = PagingFixture();
    final key = GlobalKey<FeedListState>();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FeedList(
            key: key,
            session: session,
            grid: true,
            query: const {'username': 'writer'},
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await key.currentState!.load();
    await t.pumpAndSettle();
    expect(key.currentState!.posts.map((p) => p['public_id']), ['first']);
    session.fail = false;
    final previousCalls = session.queries.length;
    await t.tap(find.text('Paging failed.'));
    await t.pumpAndSettle();
    expect(session.queries.length, previousCalls + 1);
    expect(session.queries.last['cursor'], 'page-two');
    expect(key.currentState!.posts.map((p) => p['public_id']), [
      'first',
      'second',
    ]);
    expect(key.currentState!.error, isNull);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('malformed refresh cursor cannot erase already loaded feed', (
    t,
  ) async {
    final session = FeedFixture();
    final key = GlobalKey<FeedListState>();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FeedList(
            key: key,
            session: session,
            query: const {'kind': 'post'},
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(key.currentState!.posts.single['public_id'], 'retained-post');
    session.malformed = true;
    await key.currentState!.load(refresh: true);
    await t.pumpAndSettle();
    expect(key.currentState!.error, isNotNull);
    expect(key.currentState!.posts.single['public_id'], 'retained-post');
    session.malformed = false;
    final reads = session.reads;
    final retry = find.textContaining('Tap to retry');
    await t.ensureVisible(retry);
    await t.tap(retry);
    await t.pumpAndSettle();
    expect(session.reads, reads + 1);
    expect(key.currentState!.error, isNull);
    expect(key.currentState!.posts.single['public_id'], 'retained-post');
    await t.pumpWidget(const SizedBox());
  });
}

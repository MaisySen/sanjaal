// Offline playback/response continuity, not native decoder/device proof.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/reels_page.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'story_session_test.dart' show StoryVideo;

class ReelsRefreshFixture extends Session {
  ReelsRefreshFixture() {
    user = {'public_id': 'reader', 'username': 'reader'};
  }
  bool malformed = false;
  bool badMedia = false;
  bool badUrl = false;
  @override
  Future<dynamic> call(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async => {
    'data': malformed
        ? <Map<String, dynamic>>[]
        : [
            for (var i = 0; i < 3; i++)
              {
                'public_id': 'reel-$i',
                'kind': 'reel',
                'body': 'Retained reel $i',
                'media': badMedia
                    ? [true]
                    : [
                        {
                          'type': 'video',
                          'url': badUrl ? 42 : 'https://fixture.invalid/$i.mp4',
                        },
                      ],
                'author': {'public_id': 'writer', 'username': 'writer'},
                'likes_count': 0,
                'comments_count': 0,
              },
          ],
    'next_cursor': malformed ? 42 : null,
  };
}

class ReelsPagingFixture extends ReelsRefreshFixture {
 final queries=<Map<String,String>>[];bool fail=true;
 @override Future<dynamic> call(String method,String path,{Map<String,dynamic>? body,Map<String,String>? query})async{
  queries.add(Map.from(query??{}));
  if(query?['cursor']!=null && fail)throw ApiError('Synthetic paging failure');
  final result=await super.call(method,path,body:body,query:query) as Map;
  result['next_cursor']=query?['cursor']==null?'second':null;
  if(query?['cursor']!=null)result['data']=[{...(result['data'] as List).first as Map<String,dynamic>,'public_id':'next-reel'}];
  return result;
 }
}

Future<void> flush(WidgetTester t) async {
  await t.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 25)),
  );
  await t.pump(const Duration(milliseconds: 200));
  await t.pump();
}

void main() {
  setUpAll(() async {
    final path =
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf';
    await (FontLoader('Roboto')..addFont(
          Future.value(ByteData.sublistView(File(path).readAsBytesSync())),
        ))
        .load();
  });
  testWidgets('reel pagination retry uses failed cursor without replacing loaded reels',(t)async{
    final previous=VideoPlayerPlatform.instance;VideoPlayerPlatform.instance=StoryVideo();addTearDown(()=>VideoPlayerPlatform.instance=previous);
    final session=ReelsPagingFixture();
    await t.pumpWidget(RepaintBoundary(key:const ValueKey('paging-shot'),child:MaterialApp(debugShowCheckedModeBanner:false,theme:ThemeData(fontFamily:'Roboto'),home:ReelsPage(session:session,active:true))));await flush(t);await flush(t);
    await t.drag(find.byType(PageView),const Offset(0,-600));await flush(t);await t.pumpAndSettle();expect(session.queries.last['cursor'],'second');
    expect(find.text('Could not load more.'),findsOneWidget);
    await t.runAsync(()async{final image=await t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('paging-shot'))).toImage(pixelRatio:1);final data=await image.toByteData(format:ui.ImageByteFormat.png);File('test/renders/sanjaal-reel-page-retry.png').writeAsBytesSync(data!.buffer.asUint8List());image.dispose();});
    session.fail=false;await t.tap(find.text('Try again'));await flush(t);await t.pumpAndSettle();expect(session.queries.last['cursor'],'second');expect(find.text('Retained reel 1'),findsOneWidget);expect(t.takeException(),isNull);await t.pumpWidget(const SizedBox());await flush(t);
  });
  testWidgets('reel swipes wait for explicit retry after pagination failure', (t) async {
    final previous = VideoPlayerPlatform.instance;
    VideoPlayerPlatform.instance = StoryVideo();
    addTearDown(() => VideoPlayerPlatform.instance = previous);
    final session = ReelsPagingFixture();
    await t.pumpWidget(MaterialApp(home: ReelsPage(session: session, active: true)));
    await flush(t); await flush(t);
    final pager = t.widget<PageView>(find.byType(PageView)).controller!;
    pager.jumpToPage(1); await flush(t); await t.pumpAndSettle();
    expect(session.queries.length, 2);
    expect(find.text('Could not load more.'), findsOneWidget);
    pager.jumpToPage(2); await flush(t); await t.pumpAndSettle();
    pager.jumpToPage(1); await flush(t); await t.pumpAndSettle();
    expect(session.queries.length, 2, reason: 'Swiping retained reels must not silently retry failed paging');
    session.fail = false;
    await t.tap(find.text('Try again')); await flush(t); await t.pumpAndSettle();
    expect(session.queries.length, 3);
    expect(session.queries.last['cursor'], 'second');
    expect(find.text('Could not load more.'), findsNothing);
    expect(pager.page, 1);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox()); await flush(t);
  });
  for (final kind in ['cursor', 'structure', 'url']) {
    testWidgets(
      'malformed refresh retains viewed reel, page and live player kind=$kind',
      (t) async {
        final previous = VideoPlayerPlatform.instance;
        final video = StoryVideo();
        VideoPlayerPlatform.instance = video;
        addTearDown(() => VideoPlayerPlatform.instance = previous);
        t.view.physicalSize = const Size(320, 640);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final session = ReelsRefreshFixture();
        await t.pumpWidget(
          MaterialApp(
            theme: ThemeData(fontFamily: 'Roboto'),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(1.8)),
              child: child!,
            ),
            home: RepaintBoundary(
              key: const ValueKey('reels-error-capture'),
              child: ReelsPage(session: session, active: true),
            ),
          ),
        );
        await flush(t);
        final pager = t.widget<PageView>(find.byType(PageView)).controller!;
        pager.jumpToPage(1);
        await flush(t);
        final current = t
            .widgetList<ReelItem>(find.byType(ReelItem))
            .singleWhere((r) => r.playing);
        final player = current.playback;
        final created = video.nextId;
        session.badMedia = kind == 'structure';
        session.badUrl = kind == 'url';
        session.malformed = kind == 'cursor';
        await t.tap(find.byTooltip('Refresh'));
        await flush(t);
        expect(find.byType(PageView), findsOneWidget);
        expect(pager.page, 1);
        final retained = t
            .widgetList<ReelItem>(find.byType(ReelItem))
            .singleWhere((r) => r.playing);
        expect(retained.reel['public_id'], current.reel['public_id']);
        expect(identical(retained.playback, player), true);
        expect(video.nextId, created);
        expect(find.text('Could not refresh.'), findsOneWidget);
        expect(find.text('Try again'), findsOneWidget);
        await t.runAsync(() async {
          final boundary = t.renderObject<RenderRepaintBoundary>(
            find.byKey(const ValueKey('reels-error-capture')),
          );
          final image = await boundary.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('test/renders/sanjaal-reels-retained-error.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
        session.badMedia = false;
        session.badUrl = false;
        session.malformed = false;
        await t.tap(find.text('Try again'));
        await flush(t);
        expect(find.text('Could not refresh.'), findsNothing);
        expect(t.widget<PageView>(find.byType(PageView)).controller!.page, 0);
        expect(find.byType(ReelsPage), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
        await flush(t);
      },
    );
  }
}

// Batch tests: story viewer next-photo warm-up and scroll cache extents on
// the primary lists. Controlled fixtures, not network/device evidence.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/chat_pages.dart';
import 'package:sanjaal/stories_page.dart';

import 'reference_journey_test.dart' as j;
import 'chat_history_test.dart' as ch;
import 'upload_center_test.dart' as h;

class HeldImage extends ImageProvider<HeldImage> {
  final pending = Completer<ImageInfo>();
  @override
  Future<HeldImage> obtainKey(ImageConfiguration c) => SynchronousFuture(this);
  @override
  ImageStreamCompleter loadImage(HeldImage k, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(pending.future);
}

class StoryRead extends Session {
  StoryRead() {
    user = {'public_id': 'reader', 'username': 'reader'};
  }
  @override
  Future<dynamic> call(String m, String p,
          {Map<String, dynamic>? body, Map<String, String>? query}) async =>
      {};
}

Map<String, dynamic> photoItem(String id) => {
      'public_id': 'story-$id',
      'url': 'https://fixture.invalid/$id.png',
      'caption': 'Caption $id',
      'type': 'image',
      'created_at': '2026-11-26T00:00:00Z',
    };

Map<String, dynamic> videoItem(String id) => {
      'public_id': 'story-$id',
      'url': 'https://fixture.invalid/$id.mp4',
      'type': 'video',
      'created_at': '2026-11-26T00:00:00Z',
    };

Map<String, dynamic> storyGroup(List<Map<String, dynamic>> items) => {
      'author': {'public_id': 'author', 'username': 'author'},
      'items': items,
    };

Future<void> flushStory(WidgetTester t) async {
  await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
  await t.pump();
  await t.pump(const Duration(milliseconds: 100));
}

Future<ImageInfo> frame(WidgetTester t) async =>
    (await t.runAsync(() async {
      final r = ui.PictureRecorder();
      Canvas(r).drawRect(const Rect.fromLTWH(0, 0, 20, 20), Paint()..color = Colors.blue);
      return ImageInfo(image: await r.endRecording().toImage(20, 20));
    }))!;

void main() {
  setUpAll(() async {
    final f = File(
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf');
    if (f.existsSync()) {
      await (FontLoader('Roboto')..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())))).load();
    }
  });

  group('story viewer next-photo warm-up', () {
    testWidgets('warms the next photo only after the current frame shows', (t) async {
      final one = HeldImage(), two = HeldImage();
      storyImageProvider = (u) => u.endsWith('1.png') ? one : two;
      addTearDown(() => storyImageProvider = null);
      final precached = <ImageProvider>[];
      storyPrecacheHook = (context, provider) => precached.add(provider);
      addTearDown(() => storyPrecacheHook = null);

      final s = StoryRead();
      await t.pumpWidget(MaterialApp(home: StoryViewer(session: s, group: storyGroup([photoItem('1'), photoItem('2')]))));
      await flushStory(t);
      expect(precached, isEmpty, reason: 'no warm-up before the current photo is on screen');

      one.pending.complete(await frame(t));
      await flushStory(t);
      expect(precached, hasLength(1), reason: 'the next photo warms once the current one is readable');
      expect(identical(precached.single, two), isTrue, reason: 'warm-up uses the display-size provider');

      await t.pumpWidget(const SizedBox());
      await flushStory(t);
      expect(t.takeException(), isNull);
    });

    testWidgets('skips a video next item', (t) async {
      final one = HeldImage();
      storyImageProvider = (_) => one;
      addTearDown(() => storyImageProvider = null);
      final precached = <ImageProvider>[];
      storyPrecacheHook = (context, provider) => precached.add(provider);
      addTearDown(() => storyPrecacheHook = null);

      final s = StoryRead();
      await t.pumpWidget(MaterialApp(home: StoryViewer(session: s, group: storyGroup([photoItem('1'), videoItem('2')]))));
      await flushStory(t);
      one.pending.complete(await frame(t));
      await flushStory(t);
      expect(precached, isEmpty, reason: 'videos stream; they are not image-warmed');

      await t.pumpWidget(const SizedBox());
      await flushStory(t);
      expect(t.takeException(), isNull);
    });

    testWidgets('does nothing on the last story in the group', (t) async {
      final one = HeldImage();
      storyImageProvider = (_) => one;
      addTearDown(() => storyImageProvider = null);
      final precached = <ImageProvider>[];
      storyPrecacheHook = (context, provider) => precached.add(provider);
      addTearDown(() => storyPrecacheHook = null);

      final s = StoryRead();
      await t.pumpWidget(MaterialApp(home: StoryViewer(session: s, group: storyGroup([photoItem('1')]))));
      await flushStory(t);
      one.pending.complete(await frame(t));
      await flushStory(t);
      expect(precached, isEmpty);

      await t.pumpWidget(const SizedBox());
      await flushStory(t);
      expect(t.takeException(), isNull);
    });
  });

  group('scroll cache extents', () {
    testWidgets('chat history keeps 800px of scroll cache', (t) async {
      await ch.fixture(t, (r) async => ch.json({'data': ch.page(51, 100)}), () async {
        final sv = t.widget<CustomScrollView>(find.byKey(const ValueKey('chat-history-scroll')));
        expect(sv.scrollCacheExtent?.style, CacheExtentStyle.pixel);
        expect(sv.scrollCacheExtent?.value, 800.0);
        expect(t.takeException(), isNull);
      });
    });

    testWidgets('stories rail keeps 800px of scroll cache', (t) async {
      await j.fixture(t, (s, reads) async {
        final rail = t
            .widgetList<ListView>(find.byType(ListView))
            .where((w) => w.scrollDirection == Axis.horizontal)
            .toList();
        expect(rail, isNotEmpty, reason: 'stories rail is on Home');
        expect(rail.first.scrollCacheExtent?.value, 800.0);
        expect(rail.first.scrollCacheExtent?.style, CacheExtentStyle.pixel);
        expect(t.takeException(), isNull);
      });
    });

    testWidgets('conversation list keeps 800px of scroll cache', (t) async {
      await h.fixture(
        t,
        (s, c) async {
          await t.pumpWidget(MaterialApp(home: ChatsPage(session: s)));
          await h.flush(t);
          expect(find.text('Synthetic conversation'), findsOneWidget);
          final lists = t
              .widgetList<ListView>(find.byType(ListView))
              .where((w) => w.scrollDirection == Axis.vertical && w.scrollCacheExtent != null)
              .toList();
          expect(lists, hasLength(1), reason: 'the conversation list is the cached vertical list');
          expect(lists.single.scrollCacheExtent?.value, 800.0);
          expect(lists.single.scrollCacheExtent?.style, CacheExtentStyle.pixel);
          expect(t.takeException(), isNull);
        },
        respond: (r) async {
          if (r.url.path.endsWith('/conversations')) {
            return h.json({
              'data': [
                {'public_id': 'chat', 'type': 'direct', 'title': 'Synthetic conversation'},
              ],
            });
          }
          return h.json({'data': [], 'has_more': false});
        },
      );
    });
  });
}

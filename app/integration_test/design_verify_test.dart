// Design verification harness for the v4 glass bar over scrolling content.
// Runs on a real Android emulator with a 320x844 screen at 1.8x text and
// synthetic HTTP only: no live account, no live API, nothing uploaded.
//
// It answers three questions the renders cannot:
//   1. what the capsule and badge do while rows scroll hard behind them,
//   2. what the blur costs in frame time, measured with and without it,
//   3. the real badge-to-rim clearance at 1.8x on a 320 dp device.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/chat_pages.dart';
import 'package:sanjaal/glass/glass_settings.dart';
import 'package:sanjaal/glass/glass_surface.dart';
import 'package:sanjaal/glass_nav.dart';
import 'package:sanjaal/main.dart';
import 'package:sanjaal/ph.dart';

/// Unread count the mock serves; the test changes it to prove the badge updates.
int unreadNow = 12;

Future<Directory> _outDir() async {
  Directory base;
  try {
    base = (await getExternalStorageDirectory())!;
  } catch (_) {
    base = await getApplicationDocumentsDirectory();
  }
  final d = Directory('${base.path}/design_verify');
  if (!d.existsSync()) d.createSync(recursive: true);
  return d;
}

String _ms(double v) => v.toStringAsFixed(2);

List<double> _sorted(List<double> v) {
  final c = [...v]..sort();
  return c;
}

double _pct(List<double> sorted, double p) {
  if (sorted.isEmpty) return 0;
  final i = ((sorted.length - 1) * p).round();
  return sorted[i];
}

String _stats(String label, List<double> values) {
  if (values.isEmpty) return '$label frames=0';
  final s = _sorted(values);
  final jank = s.where((v) => v > 16.7).length;
  final worst = s.last;
  return '$label frames=${s.length} p50=${_ms(_pct(s, .5))}ms p90=${_ms(_pct(s, .9))}ms '
      'p99=${_ms(_pct(s, .99))}ms max=${_ms(worst)}ms over16.7=$jank';
}

// The bar compacts on a UserScrollNotification, so the fling has to land on the
// page's vertical list. Taking the first Scrollable picked a horizontal one and
// nothing scrolled, which is why the compact bar never appeared.
Finder _verticalList(WidgetTester t) {
  final all = find.descendant(of: find.byType(ChatsPage), matching: find.byType(Scrollable));
  var best = -1;
  var bestExtent = -1.0;
  for (var i = 0; i < all.evaluate().length; i++) {
    final st = t.state<ScrollableState>(all.at(i));
    if (st.position.axis != Axis.vertical) continue;
    if (st.position.maxScrollExtent > bestExtent) {
      bestExtent = st.position.maxScrollExtent;
      best = i;
    }
  }
  if (best < 0) throw StateError('ChatsPage has no vertical scrollable');
  return all.at(best);
}

// Pill size, the count's text style and rendered box, and the clearance from
// the pill's top edge to the capsule rim, so the design side gets readings
// rather than arithmetic.
String _badgeNote(WidgetTester t, Rect capsule) {
  final bf = find.descendant(of: find.byType(GlassNavBar), matching: find.byType(Badge));
  if (bf.evaluate().isEmpty) return 'badge=none';
  final b = t.getRect(bf);
  final count = find.descendant(of: bf, matching: find.byType(Text));
  var countNote = 'count=none';
  if (count.evaluate().isNotEmpty) {
    final w = count.evaluate().first.widget as Text;
    final box = count.evaluate().first.renderObject;
    final size = box is RenderBox ? '${box.size.width.toStringAsFixed(1)}x${box.size.height.toStringAsFixed(1)}' : '?';
    countNote = 'countFont=${w.style?.fontSize?.toStringAsFixed(1) ?? '-'} countBox=$size';
  }
  return 'pill=${b.width.toStringAsFixed(1)}x${b.height.toStringAsFixed(1)} '
      'rim=${(b.top - capsule.top).toStringAsFixed(1)} $countNote';
}

Future<List<int>> _frameBytes(WidgetTester t, GlobalKey key) async {
  List<int>? out;
  await t.runAsync(() async {
    final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    out = data!.buffer.asUint8List().toList();
  });
  return out!;
}

Future<void> _shot(WidgetTester t, GlobalKey key, String name) async {
  await t.runAsync(() async {
    final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final dir = await _outDir();
    File('${dir.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    // ignore: avoid_print
    print('DESIGN_VERIFY shot $name ${dir.path}/$name.png ${image.width}x${image.height}');
  });
}

Future<void> _settle(WidgetTester t, {int rounds = 8}) async {
  for (var i = 0; i < rounds; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _until(WidgetTester t, Finder f, {int tries = 40}) async {
  for (var i = 0; i < tries && f.evaluate().isEmpty; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pump(const Duration(milliseconds: 100));
  }
  if (f.evaluate().isEmpty) {
    final texts = find
        .byType(Text)
        .evaluate()
        .map((e) => (e.widget as Text).data ?? '')
        .where((s) => s.isNotEmpty)
        .take(20)
        .toList();
    throw TestFailure('Timed out waiting for $f; visible text: $texts');
  }
}

http.Response _json(Object data) => http.Response(jsonEncode(data), 200,
    headers: {'content-type': 'application/json'});

/// The design agent's expected geometry, measured against the real widget.
/// Each line prints PASS or MISMATCH and the five glyph tops, so a shared
/// baseline is a number rather than a claim.
Future<void> _matrix(WidgetTester t) async {
  Future<void> one(
    String label,
    double width,
    double scale,
    int badge,
    int selected,
    double expectCapsule,
    double? expectIconTop,
    double? expectBadgeTop,
  ) async {
    t.view.physicalSize = Size(width, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light, fontFamily: 'Roboto'),
      builder: (c, w) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
        child: w!,
      ),
      home: Scaffold(
        body: const ColoredBox(color: Color(0xFFCCDDE9), child: SizedBox.expand()),
        bottomNavigationBar: GlassNavBar(
          items: [
            const NavItem('Home', 'house', 'house-fill'),
            const NavItem('Reels', 'play-circle', 'play-circle-fill'),
            NavItem('Chats', 'chat-circle', 'chat-circle-fill', badge: badge),
            const NavItem('Wallet', 'wallet', 'wallet-fill'),
            const NavItem('Me', 'user-circle', 'user-circle-fill'),
          ],
          index: selected,
          onSelected: (_) {},
        ),
      ),
    ));
    await t.pumpAndSettle();
    final overflow = t.takeException();
    final capsule = t.getRect(find
        .descendant(of: find.byType(GlassNavBar), matching: find.byType(GlassSurface))
        .first);
    Rect iconOf(String name) => t.getRect(find.byWidgetPredicate((w) => w is PhIcon && (w.icon == name || w.icon == '$name-fill')).last);
    final tops = <String, double>{
      'home': iconOf('house').top - capsule.top,
      'reels': iconOf('play-circle').top - capsule.top,
      'chats': iconOf('chat-circle').top - capsule.top,
      'wallet': iconOf('wallet').top - capsule.top,
      'me': iconOf('user-circle').top - capsule.top,
    };
    // Each item's own box and the rendered width of its glyph: if a wide label
    // shrinks the whole column, the glyph gets smaller, not just lower.
    final items = <String>[];
    for (final e in find.descendant(of: find.byType(GlassNavBar), matching: find.byType(GestureDetector)).evaluate()) {
      final w = e.widget as GestureDetector;
      if (w.onTap == null) continue;
      final box = e.renderObject as RenderBox;
      final r = box.localToGlobal(Offset.zero) & box.size;
      if (r.width < 40) continue;
      items.add('${r.height.toStringAsFixed(1)}@${(r.top - capsule.top).toStringAsFixed(1)}');
    }
    final glyphWidths = <String>[
      for (final n in ['house', 'play-circle', 'chat-circle', 'wallet', 'user-circle'])
        t.getSize(find.byWidgetPredicate((w) => w is PhIcon && (w.icon == n || w.icon == '$n-fill')).last).width.toStringAsFixed(1)
    ];
    final heights = tops.values.toList();
    final spread = heights.reduce((a, b) => a > b ? a : b) - heights.reduce((a, b) => a < b ? a : b);
    final baselineOk = spread < 0.6;
    final heightOk = (capsule.height - expectCapsule).abs() < 0.6;
    var badgeNote = '';
    var badgeOk = true;
    if (badge > 0) {
      final b = t.getRect(find.byType(Badge));
      final rim = b.top - capsule.top;
      badgeOk = expectBadgeTop == null || (rim - expectBadgeTop).abs() < 1.2;
      badgeNote = ' badgeTop=${rim.toStringAsFixed(1)} expectedBadgeTop=${expectBadgeTop ?? '-'} '
          'pill=${b.width.toStringAsFixed(1)}x${b.height.toStringAsFixed(1)} '
          'pillBottom=${(b.bottom - capsule.top).toStringAsFixed(1)} '
          '${_badgeNote(t, capsule)}';
    }
    final iconOk = expectIconTop == null || (heights.every((v) => (v - expectIconTop).abs() < 1.2));
    // ignore: avoid_print
    print('DESIGN_VERIFY matrix $label capsule=${capsule.height.toStringAsFixed(1)} '
        'expected=$expectCapsule ${heightOk ? 'PASS' : 'MISMATCH'} '
        'icons home=${tops['home']!.toStringAsFixed(1)} reels=${tops['reels']!.toStringAsFixed(1)} '
        'chats=${tops['chats']!.toStringAsFixed(1)} wallet=${tops['wallet']!.toStringAsFixed(1)} '
        'me=${tops['me']!.toStringAsFixed(1)} spread=${spread.toStringAsFixed(1)} '
        'baseline=${baselineOk ? 'PASS' : 'MISMATCH'} '
        'iconsVsExpected=${expectIconTop ?? '-'} ${iconOk ? 'PASS' : 'MISMATCH'}'
        '$badgeNote badgeTopCheck=${badgeOk ? 'PASS' : 'MISMATCH'} '
        'overflow=${overflow == null ? 'none' : overflow.toString().split('\n').first} '
        'itemBoxes=${items.join(',')} glyphWidths=${glyphWidths.join(',')}');
    await t.pumpWidget(const SizedBox());
  }

  // Expected values from the design agent for the reserved-label-slot build.
  await one('393x844 scale1.0 badge12 sel0', 393, 1.0, 12, 0, 74, 12.4, 8.4);
  await one('393x844 scale1.0 badge12 sel2', 393, 1.0, 12, 2, 74, 12.4, 8.4);
  await one('320x844 scale1.8 badge12 sel0', 320, 1.8, 12, 0, 108, 40.6, 13.2);
  await one('320x844 scale1.8 badge12 sel2', 320, 1.8, 12, 2, 108, 40.6, 13.2);
  await one('320x844 scale1.8 badge0 sel0', 320, 1.8, 0, 0, 74, 40.6, null);
  await one('393x844 scale1.0 badge0 sel0', 393, 1.0, 0, 0, 58, 12.4, null);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('bar heights against the design expectations', (t) async {
    await _matrix(t);
  });

  testWidgets('v4 bar over scrolling chats at 320dp 1.8x', (t) async {
    SharedPreferences.setMockInitialValues({});
    final rootKey = GlobalKey();
    final blurBuild = <double>[];
    final blurRaster = <double>[];
    final flatBuild = <double>[];
    final flatRaster = <double>[];
    var collecting = blurBuild;

    void onTimings(List<FrameTiming> list) {
      for (final f in list) {
        collecting.add(f.buildDuration.inMicroseconds / 1000);
        (identical(collecting, blurBuild) ? blurRaster : flatRaster)
            .add(f.rasterDuration.inMicroseconds / 1000);
      }
    }

    await http.runWithClient(() async {
      final s = Session();
      await t.runAsync(() => s.login('fixture', 'not-a-password'));
      await t.pumpWidget(RepaintBoundary(
        key: rootKey,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light, fontFamily: 'Roboto'),
          home: HomeShell(session: s),
        ),
      ));
      await _settle(t, rounds: 12);

      final scaler = MediaQuery.textScalerOf(t.element(find.byType(GlassNavBar)));
      final highContrast = MediaQuery.highContrastOf(t.element(find.byType(GlassNavBar)));
      final view = t.view.physicalSize / t.view.devicePixelRatio;
      // ignore: avoid_print
      print('DESIGN_VERIFY device ${view.width.toStringAsFixed(0)}x${view.height.toStringAsFixed(0)}dp '
          'scale=${scaler.scale(12)} highContrast=$highContrast reduced=${glassSettings.reduced} '
          'disableAnimations=${MediaQuery.disableAnimationsOf(t.element(find.byType(GlassNavBar)))}');

      // Chats, with 12 unread on the bar.
      await t.tap(find.byTooltip('Chats'));
      await _settle(t, rounds: 10);
      await _until(t, find.byType(ChatsPage));
      await _settle(t, rounds: 10);

      final badgeFinder = find.descendant(of: find.byType(GlassNavBar), matching: find.byType(Badge));
      final badge = t.getRect(badgeFinder);
      final capsule = t.getRect(find
          .descendant(of: find.byType(GlassNavBar), matching: find.byType(GlassSurface))
          .first);
      final bar = t.getRect(find.byType(GlassNavBar));
      // The selected tab draws its filled icon, so accept either name.
      final chatsIcon = t.getRect(find.byWidgetPredicate((w) => w is PhIcon && (w.icon == 'chat-circle' || w.icon == 'chat-circle-fill')).last);
      final overflow = t.takeException();
      Rect iconOf(String name) => t.getRect(find.byWidgetPredicate((w) => w is PhIcon && (w.icon == name || w.icon == '$name-fill')).last);
      // ignore: avoid_print
      print('DESIGN_VERIFY deviceIcons capsuleTop=${capsule.top.toStringAsFixed(1)} '
          'home=${(iconOf('house').top - capsule.top).toStringAsFixed(1)} '
          'reels=${(iconOf('play-circle').top - capsule.top).toStringAsFixed(1)} '
          'chats=${(iconOf('chat-circle').top - capsule.top).toStringAsFixed(1)} '
          'wallet=${(iconOf('wallet').top - capsule.top).toStringAsFixed(1)} '
          'me=${(iconOf('user-circle').top - capsule.top).toStringAsFixed(1)} '
          'overflow=${overflow == null ? 'none' : overflow.toString().split('\n').first}');
      // ignore: avoid_print
      print('DESIGN_VERIFY badge12 badge=${badge.width.toStringAsFixed(1)}x${badge.height.toStringAsFixed(1)} '
          'top=${badge.top.toStringAsFixed(1)} bottom=${badge.bottom.toStringAsFixed(1)} '
          'capsuleTop=${capsule.top.toStringAsFixed(1)} capsuleLeft=${capsule.left.toStringAsFixed(1)} '
          'capsuleRight=${capsule.right.toStringAsFixed(1)} capsuleBottom=${capsule.bottom.toStringAsFixed(1)} '
          'barHeight=${bar.height.toStringAsFixed(1)} '
          'rimClearanceTop=${(badge.top - capsule.top).toStringAsFixed(1)} '
          'badgeToIconGap=${(chatsIcon.top - badge.bottom).toStringAsFixed(1)} '
          'badgeOverlapsIcon=${badge.overlaps(chatsIcon)}');
      await _shot(t, rootKey, 'chats-expanded-badge12');

      final list = _verticalList(t);
      final scrollPos = t.state<ScrollableState>(list).position;
      final scrollBefore = scrollPos.pixels;
      final scrollMax = scrollPos.maxScrollExtent;

      // Hard scroll with the blur on.
      WidgetsBinding.instance.addTimingsCallback(onTimings);
      for (var i = 0; i < 4; i++) {
        await t.fling(list, const Offset(0, -700), 3000);
        await t.pump(const Duration(milliseconds: 90));
      }
      await t.pump(const Duration(milliseconds: 300));
      await _shot(t, rootKey, 'chats-scrolling-compact-badge12');
      final compactBar = t.getRect(find.byType(GlassNavBar));
      final scrollAfter = scrollPos.pixels;
      final scrolled = (scrollAfter - scrollBefore).abs() > 1;
      // ignore: avoid_print
      print('DESIGN_VERIFY scrolling barHeight=${compactBar.height.toStringAsFixed(1)} '
          'badge=${t.getRect(find.descendant(of: find.byType(GlassNavBar), matching: find.byType(Badge))).top.toStringAsFixed(1)}..${t.getRect(find.descendant(of: find.byType(GlassNavBar), matching: find.byType(Badge))).bottom.toStringAsFixed(1)} '
          'scrolled=$scrolled offset=${scrollBefore.toStringAsFixed(1)}..${scrollAfter.toStringAsFixed(1)} max=${scrollMax.toStringAsFixed(1)}');
      WidgetsBinding.instance.removeTimingsCallback(onTimings);

      // The count-change state is measured by the matrix above: pausing the app
      // for a foreground return kills the driver mid-test, which is what ended
      // two runs, so the device pass does not repeat it.
      // Same scroll with Reduce transparency on: the blur is the only difference.
      // The frame comparison and the count-change waits are measured once, in the
      // normal phase. The contrast phase is about contrast, and the job has a
      // 40 minute ceiling.
      if (!highContrast) {
      collecting = flatBuild;
      await glassSettings.setReduced(true);
      // Same starting offset and the same direction as the blur pass, so the
      // only difference between the two runs is the blur itself. Flinging back
      // the other way measured different content and a different direction.
      scrollPos.jumpTo(0);
      await _settle(t, rounds: 8);
      WidgetsBinding.instance.addTimingsCallback(onTimings);
      for (var i = 0; i < 4; i++) {
        await t.fling(list, const Offset(0, -700), 3000);
        await t.pump(const Duration(milliseconds: 90));
      }
      await t.pump(const Duration(milliseconds: 300));
      WidgetsBinding.instance.removeTimingsCallback(onTimings);
      await _shot(t, rootKey, 'chats-reduced-transparency');
      await glassSettings.setReduced(false);
      await _settle(t, rounds: 6);

      // ignore: avoid_print
      print('DESIGN_VERIFY blur ${_stats('build', blurBuild)} | ${_stats('raster', blurRaster)}');
      // ignore: avoid_print
      print('DESIGN_VERIFY noBlur ${_stats('build', flatBuild)} | ${_stats('raster', flatRaster)}');
      }

      // Checked last on purpose: a bar measured without a scroll is not a
      // measurement of the bar over scrolling content, but the frame stats
      // above are still worth having when this fails.
      expect(scrolled, isTrue,
          reason: 'the chats list never scrolled (offset ${scrollBefore.toStringAsFixed(1)} of ${scrollMax.toStringAsFixed(1)}), '
              'so the bar was measured over a still page');

      // Reduce transparency, measured where it can be seen: at an offset where a
      // row's avatar sits behind the capsule, so the blurred and the opaque
      // surface are actually different pixels. Same offset for both frames.
      final avatars = find.descendant(of: find.byType(ChatsPage), matching: find.byType(CircleAvatar));
      final capsuleFinder = find
          .descendant(of: find.byType(GlassNavBar), matching: find.byType(GlassSurface))
          .first;
      var avatarOffset = -1.0;
      for (var step = 0; step < 30 && avatarOffset < 0; step++) {
        final target = (scrollAfter + step * 24).clamp(0.0, scrollMax);
        scrollPos.jumpTo(target);
        await _settle(t, rounds: 3);
        final capRect = t.getRect(capsuleFinder);
        for (final e in avatars.evaluate()) {
          final box = e.renderObject;
          if (box is! RenderBox) continue;
          final r = box.localToGlobal(Offset.zero) & box.size;
          if (r.overlaps(capRect)) {
            avatarOffset = target;
            break;
          }
        }
      }
      final reducedCapsule = t.getRect(capsuleFinder);
      // ignore: avoid_print
      print('DESIGN_VERIFY transparency avatarBehind=${avatarOffset >= 0} offset=${avatarOffset.toStringAsFixed(1)} '
          'capsule=${reducedCapsule.height.toStringAsFixed(1)} '
          'disableAnimations=${MediaQuery.disableAnimationsOf(t.element(find.byType(GlassNavBar)))} '
          '${_badgeNote(t, reducedCapsule)}');
      await _shot(t, rootKey, 'transparency-blur');
      final blurPixels = await _frameBytes(t, rootKey);
      await glassSettings.setReduced(true);
      await _settle(t, rounds: 6);
      final opaqueCapsule = t.getRect(capsuleFinder);
      // ignore: avoid_print
      print('DESIGN_VERIFY transparencyOpaque capsule=${opaqueCapsule.height.toStringAsFixed(1)} '
          'capsuleTop=${(opaqueCapsule.top - reducedCapsule.top).toStringAsFixed(1)} ${_badgeNote(t, opaqueCapsule)}');
      await _shot(t, rootKey, 'transparency-opaque');
      final opaquePixels = await _frameBytes(t, rootKey);
      var differing = 0;
      var total = 0;
      final shortest = blurPixels.length < opaquePixels.length ? blurPixels.length : opaquePixels.length;
      for (var i = 0; i < shortest; i++) {
        final d = (blurPixels[i] - opaquePixels[i]).abs();
        if (d > 0) differing++;
        total += d;
      }
      // ignore: avoid_print
      print('DESIGN_VERIFY transparencyPixels differing=$differing of $shortest '
          'meanAbs=${(shortest == 0 ? 0 : total / shortest).toStringAsFixed(3)}');
      await glassSettings.setReduced(false);
      await _settle(t, rounds: 6);

      // The count-change state: the same bar at 12, at 3 and at none, so the
      // numbers say whether the bar moves when the count does.
      void barState(String tag) {
        final cap = t.getRect(capsuleFinder);
        final barRect = t.getRect(find.byType(GlassNavBar));
        Rect ic(String name) => t.getRect(find.byWidgetPredicate(
            (w) => w is PhIcon && (w.icon == name || w.icon == '$name-fill')).last);
        final exc = t.takeException();
        // ignore: avoid_print
        print('DESIGN_VERIFY countchange $tag barHeight=${barRect.height.toStringAsFixed(1)} '
            'capsule=${cap.height.toStringAsFixed(1)} '
            'icons home=${(ic('house').top - cap.top).toStringAsFixed(1)} '
            'chats=${(ic('chat-circle').top - cap.top).toStringAsFixed(1)} '
            'wallet=${(ic('wallet').top - cap.top).toStringAsFixed(1)} '
            'me=${(ic('user-circle').top - cap.top).toStringAsFixed(1)} '
            '${_badgeNote(t, cap)} '
            'overflow=${exc == null ? 'none' : exc.toString().split('\n').first}');
      }

      // Count change, measured by rendering the same shell at each count. The live
      // path is the 30 second poll plus a tab retap, and the integration harness
      // cannot drive either reliably, so the state is measured rather than the
      // transition: same tree, same config, only the count differs.
      Future<void> shellAt(int count) async {
        unreadNow = count;
        final session = Session();
        await t.runAsync(() => session.login('fixture', 'not-a-password'));
        await t.pumpWidget(RepaintBoundary(
          key: rootKey,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildTheme(Brightness.light, fontFamily: 'Roboto'),
            home: HomeShell(session: session),
          ),
        ));
        await _settle(t, rounds: 12);
        await t.tap(find.byTooltip('Chats'));
        await _settle(t, rounds: 10);
        await _until(t, find.byType(ChatsPage));
        await _settle(t, rounds: 8);
      }

      if (!highContrast) {
        // ignore: avoid_print
        print('DESIGN_VERIFY countchange method=render-at-count');
        await shellAt(12);
        barState('count12');
        await _shot(t, rootKey, 'count12');
        await shellAt(3);
        barState('count3');
        await _shot(t, rootKey, 'count3');
        await shellAt(0);
        barState('count0');
        await _shot(t, rootKey, 'count0');
      }
      unreadNow = 12;

      // The compact bar only exists below the large-text threshold
      // (collapsed = compact && !largeText), so at 1.8x it can never appear.
      // Measure it here at normal text on a 393 wide screen instead.
      t.view.physicalSize = const Size(393, 844);
      t.view.devicePixelRatio = 1;
      await t.pumpWidget(RepaintBoundary(
        key: rootKey,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light, fontFamily: 'Roboto'),
          builder: (c, w) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.0)),
            child: w!,
          ),
          home: HomeShell(session: s),
        ),
      ));
      await _settle(t, rounds: 12);
      await t.tap(find.byTooltip('Chats'));
      await _settle(t, rounds: 10);
      await _until(t, find.byType(ChatsPage));
      await _settle(t, rounds: 10);
      final compactList = _verticalList(t);
      final compactPos = t.state<ScrollableState>(compactList).position;
      final compactBefore = compactPos.pixels;
      for (var i = 0; i < 4; i++) {
        await t.fling(compactList, const Offset(0, -700), 3000);
        await t.pump(const Duration(milliseconds: 90));
      }
      await t.pump(const Duration(milliseconds: 400));
      await _settle(t, rounds: 6);
      final compactAfter = compactPos.pixels;
      final compactBarRect = t.getRect(find.byType(GlassNavBar));
      final compactCapsule = t.getRect(find
          .descendant(of: find.byType(GlassNavBar), matching: find.byType(GlassSurface))
          .first);
      final compactOverflow = t.takeException();
      final compactBadgeFinder = find.descendant(of: find.byType(GlassNavBar), matching: find.byType(Badge));
      final compactBadge =
          compactBadgeFinder.evaluate().isEmpty ? null : t.getRect(compactBadgeFinder);
      Rect compactIcon(String name) => t.getRect(find.byWidgetPredicate(
          (w) => w is PhIcon && (w.icon == name || w.icon == '$name-fill')).last);
      final chatsGlyph = compactIcon('chat-circle');
      // ignore: avoid_print
      print('DESIGN_VERIFY compact barHeight=${compactBarRect.height.toStringAsFixed(1)} '
          'capsule=${compactCapsule.height.toStringAsFixed(1)} top=${compactCapsule.top.toStringAsFixed(1)} '
          'scrolled=${(compactAfter - compactBefore).abs() > 1} '
          'offset=${compactBefore.toStringAsFixed(1)}..${compactAfter.toStringAsFixed(1)} '
          'icons home=${(compactIcon('house').top - compactCapsule.top).toStringAsFixed(1)} '
          'reels=${(compactIcon('play-circle').top - compactCapsule.top).toStringAsFixed(1)} '
          'chats=${(chatsGlyph.top - compactCapsule.top).toStringAsFixed(1)} '
          'wallet=${(compactIcon('wallet').top - compactCapsule.top).toStringAsFixed(1)} '
          'me=${(compactIcon('user-circle').top - compactCapsule.top).toStringAsFixed(1)} '
          '${_badgeNote(t, compactCapsule)} '
          'badgeTop=${compactBadge == null ? '-' : compactBadge.top.toStringAsFixed(1)} '
          'overlapsIcon=${compactBadge == null ? '-' : compactBadge.overlaps(chatsGlyph)} '
          'overflow=${compactOverflow == null ? 'none' : compactOverflow.toString().split('\n').first}');
      await _shot(t, rootKey, 'compact-393-normal-scrolled-badge12');
      expect(compactBarRect.height < 100, isTrue,
          reason: 'the bar did not compact at normal text: height ${compactBarRect.height.toStringAsFixed(1)}');

      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    }, () => MockClient((r) async {
      final p = r.url.path;
      if (p.endsWith('/oauth/token')) return _json({'access_token': 'x', 'expires_in': 3600, 'refresh_token': 'r'});
      if (p.endsWith('/auth/me')) {
        return _json({
          'features': {'polls': true},
          'user': {'public_id': 'me', 'name': 'Fixture member', 'username': 'fixture'}
        });
      }
      if (p.endsWith('/notifications/summary')) return _json({'unread_messages': unreadNow, 'unread_notifications': 3});
      if (p.endsWith('/home')) {
        return _json({
          'feed': {'data': [], 'next_cursor': null},
          'stories': {'data': []},
          'unread_messages': unreadNow,
        });
      }
      if (p.endsWith('/conversations')) {
        return _json({
          'data': [
            for (var i = 0; i < 40; i++)
              {
                'public_id': 'c$i',
                'type': i % 5 == 0 ? 'group' : 'direct',
                'title': 'Fixture chat $i',
                'unread': i < 12 ? 1 : 0,
                'last_message': {'kind': 'text', 'body': 'Row $i scrolls behind the bar', 'created_at': '2026-12-12T00:00:00Z'},
              }
          ],
          'next_cursor': null,
        });
      }
      if (p.endsWith('/wallet')) return _json({'balance': 0, 'entries': [], 'topup': {}});
      if (p.endsWith('/users/fixture')) {
        return _json({'user': {'public_id': 'me', 'username': 'fixture', 'name': 'Fixture member'}});
      }
      return _json({'data': [], 'next_cursor': null, 'unread_messages': unreadNow});
    }));
  });
}

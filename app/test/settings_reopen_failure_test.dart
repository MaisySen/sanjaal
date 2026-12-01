// Offline route continuity. No native persistence or real account operations.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sanjaal/appearance_settings_page.dart';
import 'package:sanjaal/language_settings_page.dart';
import 'package:sanjaal/ui.dart';

void main() {
  setUpAll(() async {
    for (final font in [
      (
        'Roboto',
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
      ),
      ('NotoDev', 'assets/fonts/NotoSansDevanagari.ttf'),
    ]) {
      await (FontLoader(font.$1)..addFont(
            Future.value(ByteData.sublistView(File(font.$2).readAsBytesSync())),
          ))
          .load();
    }
  });
  for (final language in [false, true]) {
    testWidgets(
      'failed ${language ? 'language' : 'appearance'} save remains explained after reopening',
      (t) async {
        const channel = MethodChannel('plugins.flutter.io/shared_preferences');
        var fail = true;
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getAll' ||
              call.method == 'getAllWithParameters') {
            return <String, Object>{};
          }
          return !fail;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        SharedPreferences.resetStatic();
        prefs.lang = 'en';
        prefs.mode = ThemeMode.dark;
        addTearDown(() => prefs.lang = 'en');
        Widget page() => language
            ? const LanguageSettingsPage()
            : const AppearanceSettingsPage();
        final message = language
            ? 'Language changed for now, but could not be saved. Choose it again to retry.'
            : 'Appearance changed for now, but could not be saved. Choose it again to retry.';
        Future<void> open() async {
          await t.pumpWidget(
            MaterialApp(
              theme: ThemeData(
                fontFamily: 'Roboto',
                fontFamilyFallback: const ['NotoDev'],
              ),
              home: RepaintBoundary(
                key: const ValueKey('reopen-capture'),
                child: page(),
              ),
            ),
          );
          await t.pumpAndSettle();
        }

        await open();
        await t.tap(find.text(language ? 'नेपाली' : 'Light'));
        await t.pumpAndSettle();
        expect(find.text(t_(message)), findsOneWidget);
        await t.pumpWidget(const SizedBox());
        await open();
        expect(find.text(t_(message)), findsOneWidget);
        await t.runAsync(() async {
          final boundary = t.renderObject<RenderRepaintBoundary>(
            find.byKey(const ValueKey('reopen-capture')),
          );
          final image = await boundary.toImage(pixelRatio: 1);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File(
            'test/renders/sanjaal-reopened-${language ? 'language' : 'appearance'}-error.png',
          ).writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
        fail = false;
        await t.tap(find.text(language ? 'नेपाली' : 'Light'));
        await t.pumpAndSettle();
        expect(find.text(t_(message)), findsNothing);
        await t.pumpWidget(const SizedBox());
      },
    );
  }
}

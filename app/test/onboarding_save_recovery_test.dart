// Offline preference failure, not native storage/restart proof.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sanjaal/main.dart';
import 'package:sanjaal/ui.dart' show prefs, AppPrefs;
import 'package:sanjaal/onboarding_page.dart';
import 'package:sanjaal/auth_page.dart';

void main() {
  setUpAll(() async {
    await (FontLoader('Roboto')..addFont(
          Future.value(
            ByteData.sublistView(
              File(
                '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
              ).readAsBytesSync(),
            ),
          ),
        ))
        .load();
  });
  for (final create in [false, true]) {
    for (final throwsWrite in [false, true]) {
      testWidgets(
        'onboarding persistence failure (create=$create throws=$throwsWrite) stays visible and retry advances once',
        (t) async {
          final messenger =
              TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
          const channel = MethodChannel(
            'plugins.flutter.io/shared_preferences',
          );
          bool fail = true;
          int writes = 0;
          final hold = Completer<void>();
          messenger.setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'getAll' ||
                call.method == 'getAllWithParameters') {
              return {'flutter.onboarded': false};
            }
            if (call.method == 'setBool') {
              writes++;
              await hold.future;
              if (fail && throwsWrite) {
                throw PlatformException(code: 'write_failed');
              }
              return !fail;
            }
            throw StateError('Unexpected preference operation ${call.method}');
          });
          addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
          SharedPreferences.resetStatic();
          FlutterSecureStorage.setMockInitialValues({});
          prefs.ready = false;
          await t.pumpWidget(const SanjaalApp(fontFamily: 'Roboto'));
          Future<void> flush() async {
            await t.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 30)),
            );
            await t.pumpAndSettle();
          }

          await flush();
          expect(find.byType(OnboardingPage), findsOneWidget);
          final button = find.text(create ? 'Create an account' : 'Sign in');
          await t.ensureVisible(button);
          await t.tap(button);
          await t.pump();
          await t.tap(button);
          await t.pump();
          expect(writes, 1);
          hold.complete();
          await flush();
          expect(find.byType(OnboardingPage), findsOneWidget);
          expect(prefs.seenOnboarding, false);
          expect(
            find.text('Could not save your welcome choice. Try again.'),
            findsOneWidget,
          );
          await t.runAsync(() async {
            final boundary = t.renderObject<RenderRepaintBoundary>(
              find.byType(RepaintBoundary).first,
            );
            final image = await boundary.toImage(pixelRatio: 1);
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            await File('test/renders/sanjaal-onboarding-save-error.png')
                .writeAsBytes(data!.buffer.asUint8List());
          });
          final reread = AppPrefs();
          await reread.load();
          expect(reread.seenOnboarding, false);
          fail = false;
          await t.tap(button);
          await flush();
          expect(writes, 2);
          expect(find.byType(AuthPage), findsOneWidget);
          expect(
            t.widget<AuthPage>(find.byType(AuthPage)).initialRegister,
            create,
          );
          expect(prefs.seenOnboarding, true);
          await t.pumpWidget(const SizedBox());
        },
      );
    }
  }
}

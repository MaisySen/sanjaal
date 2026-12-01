// Offline preferences only. No native durability or process restart proof.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sanjaal/ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final language in [false, true]) {
    for (final throwsWrite in [false, true]) {
      test(
        'failed ${language ? 'language' : 'theme'} save keeps preview, not cache (throws=$throwsWrite)',
        () async {
          final messenger =
              TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
          const channel = MethodChannel(
            'plugins.flutter.io/shared_preferences',
          );
          var fail = true;
          final disk = <String, Object>{
            'flutter.lang': 'en',
            'flutter.theme': 'dark',
          };
          messenger.setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'getAll' ||
                call.method == 'getAllWithParameters') {
              return Map<String, Object>.from(disk);
            }
            if (call.method == 'setString') {
              if (fail) {
                if (throwsWrite) {
                  throw PlatformException(code: 'fixture_failure');
                }
                return false;
              }
              final args = Map<String, dynamic>.from(call.arguments as Map);
              disk[args['key'] as String] = args['value'] as String;
              return true;
            }
            throw StateError('Unexpected preference operation');
          });
          addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
          SharedPreferences.resetStatic();
          final preview = AppPrefs();
          await preview.load();
          Future<void> save() => language
              ? preview.setLang('ne')
              : preview.setMode(ThemeMode.light);
          await expectLater(save(), throwsA(anything));
          expect(preview.lang, language ? 'ne' : 'en');
          expect(preview.mode, language ? ThemeMode.dark : ThemeMode.light);
          final reread = AppPrefs();
          await reread.load();
          expect(reread.lang, 'en');
          expect(reread.mode, ThemeMode.dark);
          fail = false;
          await save();
          final afterRetry = AppPrefs();
          await afterRetry.load();
          expect(afterRetry.lang, language ? 'ne' : 'en');
          expect(afterRetry.mode, language ? ThemeMode.dark : ThemeMode.light);
        },
      );
    }
  }
}

// Offline cache/queue contract, not atomic two-key/native storage proof.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sanjaal/glass/glass_settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final failingKey in ['glass_transparency', 'glass_reduced']) {
    for (final throwsWrite in [false, true]) {
      test(
        'glass $failingKey failure reloads actual partial disk state throws=$throwsWrite',
        () async {
          const channel = MethodChannel(
            'plugins.flutter.io/shared_preferences',
          );
          final messenger =
              TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
          final disk = <String, Object>{
            'flutter.glass_transparency': .5,
            'flutter.glass_reduced': false,
          };
          var fail = true;
          messenger.setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'getAll' ||
                call.method == 'getAllWithParameters') {
              return Map<String, Object>.from(disk);
            }
            final args = Map<String, dynamic>.from(call.arguments as Map);
            final key = args['key'] as String;
            if (fail && key == 'flutter.$failingKey') {
              if (throwsWrite) {
                throw PlatformException(code: 'fixture_failure');
              }
              return false;
            }
            disk[key] = args['value'] as Object;
            return true;
          });
          addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
          SharedPreferences.resetStatic();
          final preview = GlassSettings();
          preview.previewTransparency(.8);
          await expectLater(preview.setReduced(true), throwsA(anything));
          expect(preview.transparency, .8);
          expect(preview.reduced, true);
          expect(preview.saveFailed, true);
          expect(preview.saving, false);
          final reread = GlassSettings();
          await reread.load();
          expect(reread.transparency, disk['flutter.glass_transparency']);
          expect(reread.reduced, disk['flutter.glass_reduced']);
          fail = false;
          await preview.save();
          expect(preview.saveFailed, false);
          final afterRetry = GlassSettings();
          await afterRetry.load();
          expect(afterRetry.transparency, .8);
          expect(afterRetry.reduced, true);
        },
      );
    }
  }
}

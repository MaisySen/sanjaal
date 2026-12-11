// Emulator check of the real Android contact picker with one synthetic contact.
// .github/ci/contacts_picker_gate.sh seeds that contact and taps it while this
// call is open; the test proves what the app receives and that nothing is kept.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sanjaal/contacts_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

const syntheticName = String.fromEnvironment('CONTACT_NAME', defaultValue: 'Sanjaal Test Contact');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the system picker returns only the chosen display name', (tester) async {
    late ContactPickResult picked;
    await tester.runAsync(() async {
      picked = await const ContactPicker().pick();
    });
    expect(picked.unavailable, isFalse,
        reason: 'the system picker must open on this emulator (${picked.error})');
    expect(picked.dismissed, isFalse, reason: 'the gate script selects the synthetic contact');
    expect(picked.name, syntheticName);
  });

  testWidgets('the picker result keeps no contact data on the device', (tester) async {
    await tester.runAsync(() async {
      final prefs = await SharedPreferences.getInstance();
      for (final key in prefs.getKeys()) {
        expect(key.toLowerCase().contains('contact'), isFalse, reason: 'no contact key may be persisted');
        expect('${prefs.get(key)}'.contains(syntheticName), isFalse, reason: 'no contact value may be persisted');
      }
    });
  });

  testWidgets('a platform without the picker reports unavailable, not a silent no-op', (tester) async {
    late ContactPickResult result;
    await tester.runAsync(() async {
      result = await ContactPicker(channel: const MethodChannel('au.fintex.sanjaal/contact-picker-absent')).pick();
    });
    expect(result.unavailable, isTrue);
    expect(result.name, isNull);
  });
}

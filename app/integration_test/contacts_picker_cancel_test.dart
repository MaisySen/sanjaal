// Emulator check: cancelling the system contact picker returns nothing, so the
// username path stays the way people add someone.
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sanjaal/contacts_picker.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('cancelling the picker returns no name', (tester) async {
    late ContactPickResult picked;
    await tester.runAsync(() async {
      picked = await const ContactPicker().pick();
    });
    expect(picked.unavailable, isFalse,
        reason: 'the system picker must be open before back is pressed (${picked.error})');
    expect(picked.dismissed, isTrue, reason: 'back on an open picker returns nothing');
    expect(picked.name, isNull);
  });
}

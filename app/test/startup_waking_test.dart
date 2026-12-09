import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/main.dart';

void main() {
  Widget host(bool waiting) => MaterialApp(home: StartupWaking(waitingOnServer: waiting));

  testWidgets('shows only the logo at first', (tester) async {
    await tester.pumpWidget(host(true));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Waking Sanjaal up'), findsNothing);
  });

  testWidgets('says the server is waking after 5 seconds', (tester) async {
    await tester.pumpWidget(host(true));
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Waking Sanjaal up'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('stays quiet when only local preferences are loading', (tester) async {
    await tester.pumpWidget(host(false));
    await tester.pump(const Duration(seconds: 8));
    expect(find.text('Waking Sanjaal up'), findsNothing);
  });
}

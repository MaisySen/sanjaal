// Android polish: auth, sign-up, forgot password and onboarding in both themes. Fixture renders.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/auth_page.dart';
import 'package:sanjaal/onboarding_page.dart';
import 'package:sanjaal/password_recovery_page.dart';
import 'package:sanjaal/main.dart' show buildTheme;

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    final file = File(f);
    if (file.existsSync()) l.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
  }
  await l.load();
}

void main() {
  setUpAll(() async {
    final dir = '${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts';
    await _font('Roboto', ['$dir/Roboto-Regular.ttf', '$dir/Roboto-Medium.ttf', '$dir/Roboto-Bold.ttf']);
    await _font('MaterialIcons', ['$dir/MaterialIcons-Regular.otf']);
  });
  for (final sc in ['signin', 'signup', 'forgot', 'onboarding']) for (final b in [Brightness.light, Brightness.dark]) {
    testWidgets('auth $sc ${b.name}', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await http.runWithClient(() async {
        SharedPreferences.setMockInitialValues({});
        final s = Session();
        final key = GlobalKey();
        final Widget home = switch (sc) {
          'signin' => AuthPage(session: s),
          'signup' => AuthPage(session: s, initialRegister: true),
          'forgot' => PasswordRecoveryPage(session: s, initialEmail: ''),
          _ => const OnboardingPage(),
        };
        await tester.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(debugShowCheckedModeBanner: false, theme: buildTheme(b, fontFamily: 'Roboto'), home: home)));
        for (var i = 0; i < 5; i++) { await tester.pump(const Duration(milliseconds: 100)); }
        await tester.runAsync(() async {
          final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1);
          final data = await img.toByteData(format: ui.ImageByteFormat.png);
          Directory('test/renders/polish').createSync(recursive: true);
          File('test/renders/polish/auth_${sc}_${b.name}.png').writeAsBytesSync(data!.buffer.asUint8List());
        });
        await tester.pumpWidget(const SizedBox());
      }, () => MockClient((r) async => http.Response(jsonEncode({}), 200)));
    });
  }
}

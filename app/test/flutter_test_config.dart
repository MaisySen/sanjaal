import 'dart:async';

import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Mock the Firebase core platform channel globally: Session construction
  // fire-and-forgets push registration, which awaits Firebase.initializeApp.
  // Without a handler the channel error can land after a test completes and
  // flake it ("This test failed after it had already completed").
  setupFirebaseCoreMocks();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  await testMain();
}

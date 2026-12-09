// Guards the white-screen startup crash: main() must create the Flutter binding
// before anything reads PaintingBinding.instance (ca761e7 broke this and shipped).
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('main() initializes the binding as its first statement', () {
    final src = File('lib/main.dart').readAsStringSync();
    final start = src.indexOf('void main() {');
    expect(start, greaterThanOrEqualTo(0));
    final body = src.substring(start + 'void main() {'.length);
    final firstCode = body
        .split('\n')
        .map((l) => l.trim())
        .firstWhere((l) => l.isNotEmpty && !l.startsWith('//'));
    expect(firstCode, 'WidgetsFlutterBinding.ensureInitialized();');
  });
}

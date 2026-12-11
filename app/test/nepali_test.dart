import 'package:flutter_test/flutter_test.dart';
import 'package:sanjaal/ui.dart' show ago, n_, prefs, t_, tf_;

void main() {
  test('Nepali strings resolve, English is the fallback', () {
    prefs.lang = 'ne';
    expect(t_('Live rooms'), 'लाइभ कोठा');
    expect(t_('Move to listeners'), 'श्रोतामा सार्नुहोस्');
    expect(t_('A string with no translation'), 'A string with no translation');
    prefs.lang = 'en';
    expect(t_('Live rooms'), 'Live rooms');
  });

  test('counts, dates and times use Devanagari digits only in Nepali', () {
    prefs.lang = 'en';
    expect(n_('12:04'), '12:04');
    expect(tf_('{n} members', {'n': 8}), '8 members');
    prefs.lang = 'ne';
    expect(n_('12:04'), '१२:०४');
    expect(n_('1:02:03'), '१:०२:०३');
    expect(n_('2026-12-11'), '२०२६-१२-११');
    expect(tf_('{n} members', {'n': 8}), '८ जना सदस्य');
    expect(n_('no digits here'), 'no digits here');
    prefs.lang = 'en';
  });

  test('relative times follow the app language', () {
    final twoHoursAgo = DateTime.now().subtract(const Duration(hours: 2)).toIso8601String();
    prefs.lang = 'en';
    expect(ago(twoHoursAgo), '2h');
    prefs.lang = 'ne';
    expect(ago(twoHoursAgo), '२h');
    prefs.lang = 'en';
  });
}

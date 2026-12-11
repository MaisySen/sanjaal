// Contacts-based group adding: the picker opens only on an explicit tap, only
// the chosen name is used, phone numbers never appear, matching stays off, and
// the username path still works.
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/chat_pages.dart';
import 'package:sanjaal/contacts_picker.dart';
import 'package:sanjaal/main.dart' show buildTheme;
import 'package:sanjaal/ui.dart' show prefs;
import 'package:shared_preferences/shared_preferences.dart';
import 'upload_center_test.dart' as h;

Map<String, dynamic> convo() => {
  'public_id': 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee',
  'type': 'group',
  'title': 'Synthetic group',
  'my_role': 'owner',
  'ownership_revision': 'a' * 64,
  'members': [
    {'public_id': '11111111-2222-3333-4444-555555555555', 'username': 'owner', 'name': 'Synthetic Owner', 'group_role': 'owner'},
    {'public_id': '11111111-2222-3333-4444-666666666666', 'username': 'next', 'name': 'Synthetic Next', 'group_role': 'member'},
  ],
};

void main() {
  setUp(() => prefs.lang = 'en');

  Future<void> mount(WidgetTester t, Session s, Future<ContactPickResult> Function() pick, {List<String>? posted}) async {
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.light, fontFamily: 'Roboto'),
      home: GroupInfoPage(session: s, convo: convo(), pickContact: pick),
    ));
    await h.flush(t);
  }

  testWidgets('no picker opens until add from contacts is tapped, and a pick sends nothing', (t) async {
    var picks = 0;
    var posts = 0;
    await h.fixture(t, (s, _) async {
      s.user = {'public_id': '11111111-2222-3333-4444-555555555555', 'username': 'owner'};
      await mount(t, s, () async {
        picks++;
        return const ContactPickResult.picked('Asha Gurung');
      });
      expect(picks, 0, reason: 'opening the group screen must not ask for contacts');
      await t.tap(find.text('Add people'));
      await h.flush(t);
      expect(picks, 0, reason: 'the dialog alone must not open the picker');
      await t.tap(find.text('Add from contacts'));
      await h.flush(t);
      expect(picks, 1);
      expect(find.text('Asha Gurung'), findsOneWidget);
      expect(find.textContaining('Matching a contact to an account is not available yet'), findsOneWidget);
      // Nothing is sent: the picked contact is not turned into a member request.
      await t.tap(find.widgetWithText(FilledButton, 'Add'));
      await h.flush(t);
      expect(posts, 0);
    }, respond: (r) async {
      if (r.method == 'POST') posts++;
      return h.json({'conversation': convo()});
    });
  });

  testWidgets('a dismissed picker changes nothing and keeps the username path', (t) async {
    var posts = 0;
    await h.fixture(t, (s, _) async {
      s.user = {'public_id': '11111111-2222-3333-4444-555555555555', 'username': 'owner'};
      await mount(t, s, () async => const ContactPickResult.dismissed());
      await t.tap(find.text('Add people'));
      await h.flush(t);
      await t.tap(find.text('Add from contacts'));
      await h.flush(t);
      expect(find.textContaining('Matching a contact'), findsNothing);
      await t.enterText(find.byType(TextField), 'asha');
      await t.tap(find.widgetWithText(FilledButton, 'Add'));
      await h.flush(t);
      expect(posts, 1);
    }, respond: (r) async {
      if (r.method == 'POST') {
        posts++;
        expect(jsonEncode(r.body), contains('asha'));
        return h.json({'conversation': convo()});
      }
      return h.json({'conversation': convo()});
    });
  });

  testWidgets('a device without a picker says so and sends nothing', (t) async {
    var posts = 0;
    await h.fixture(t, (s, _) async {
      s.user = {'public_id': '11111111-2222-3333-4444-555555555555', 'username': 'owner'};
      await mount(t, s, () async => const ContactPickResult.unavailable());
      await t.tap(find.text('Add people'));
      await h.flush(t);
      await t.tap(find.text('Add from contacts'));
      await h.flush(t);
      expect(find.textContaining('Contacts are not available on this device'), findsOneWidget);
      await t.tap(find.widgetWithText(FilledButton, 'Add'));
      await h.flush(t);
      expect(posts, 0);
    }, respond: (r) async {
      if (r.method == 'POST') posts++;
      return h.json({'conversation': convo()});
    });
  });
}

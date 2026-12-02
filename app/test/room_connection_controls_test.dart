// Synthetic RoomView transport state. No actual room/audio/device/network.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/rooms_page.dart';

void main() {
  for (final ready in [false, true])
    testWidgets('room interaction follows confirmed connection ready=$ready', (
      t,
    ) async {
      final chat = TextEditingController(text: 'Keep my room draft');
      final actions = <String>[];
      await t.pumpWidget(
        MaterialApp(
          home: RoomView(
            title: 'Synthetic room',
            status: ready ? 'Live' : 'Disconnected',
            failed: false,
            isHost: false,
            speaker: false,
            muted: true,
            handUp: false,
            inRoom: 1,
            hands: const {},
            stage: const [],
            messages: const [],
            chat: chat,
            interactionReady: ready,
            onEnd: () {},
            onToggleMic: () {},
            onRaise: () => actions.add('hand'),
            onGift: () => actions.add('gift'),
            onAllow: (_, allow) {},
            onDismissHand: (_) {},
            onSend: () => actions.add('send'),
          ),
        ),
      );
      await t.pumpAndSettle();
      final input = t.widget<TextField>(find.byType(TextField));
      final send = t.widget<IconButton>(
        find.byWidgetPredicate((w) => w is IconButton && w.tooltip == 'Send'),
      );
      final gift = t.widget<IconButton>(
        find.byWidgetPredicate(
          (w) => w is IconButton && w.tooltip == 'Send a gift',
        ),
      );
      final raise = t.widget<OutlinedButton>(find.byType(OutlinedButton));
      expect(input.enabled ?? true, ready);
      expect(send.onPressed != null, ready);
      expect(gift.onPressed != null, ready);
      expect(raise.onPressed != null, ready);
      if (ready) {
        send.onPressed!();
        gift.onPressed!();
        raise.onPressed!();
        expect(actions, ['send', 'gift', 'hand']);
      } else
        expect(actions, isEmpty);
      expect(chat.text, 'Keep my room draft');
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      chat.dispose();
    });
}

/// Local SDK acceptance is not proof that another room member received a packet.
/// Do not retry a rejected/uncertain publish automatically.
class RoomPublish {
  bool busy = false;
  Future<void> attempt({
    required bool Function() isActive,
    required Future<void> Function() publish,
    required void Function() accepted,
    required void Function() unconfirmed,
    required void Function() changed,
  }) async {
    if (busy || !isActive()) return;
    busy = true;
    changed();
    try {
      if (!isActive()) return;
      await publish();
      if (isActive()) accepted();
    } catch (_) {
      if (isActive()) unconfirmed();
    } finally {
      busy = false;
      changed();
    }
  }
}

/// Backend permission acceptance precedes a room packet. Neither proves that
/// the listener received an offer. Do not replay either phase automatically.
Future<void> publishRoomSpeakerChange({
  required bool Function() isActive,
  required Future<dynamic> Function() permission,
  required Future<void> Function() packet,
}) async {
  if (!isActive()) throw StateError('Room action is no longer current');
  final receipt = await permission();
  if (receipt is! Map || receipt['ok'] != true) {
    throw const FormatException('Unconfirmed room permission receipt');
  }
  if (!isActive()) throw StateError('Room action is no longer current');
  await packet();
}

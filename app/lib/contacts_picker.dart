import 'dart:async';

import 'package:flutter/services.dart' show MethodChannel, MissingPluginException, PlatformException;

/// Opens the system contact picker and returns only the chosen contact's
/// display name. The app never lists or reads the address book, never uploads
/// it, and never receives a phone number, so there is nothing to leak to a
/// group member and nothing to keep.
class ContactPicker {
  const ContactPicker({this.channel});
  /// Overridable so a test can prove the unavailable path with a channel no
  /// platform registers.
  final MethodChannel? channel;
  static const defaultChannel = MethodChannel('au.fintex.sanjaal/contact-picker');
  MethodChannel get _channel => channel ?? defaultChannel;

  Future<ContactPickResult> pick() async {
    try {
      final value = await _channel.invokeMethod<String>('pick').timeout(const Duration(minutes: 2));
      final name = value?.trim() ?? '';
      if (name.isEmpty) return const ContactPickResult.dismissed();
      return ContactPickResult.picked(name);
    } on MissingPluginException {
      return const ContactPickResult.unavailable('no platform picker channel');
    } on PlatformException catch (e) {
      return ContactPickResult.unavailable('${e.code}: ${e.message}');
    } on TimeoutException {
      return const ContactPickResult.unavailable('the picker never answered in 2 minutes');
    }
  }
}

/// One pick attempt: a chosen name, a dismissed picker, or a device that cannot
/// show one. Nothing here carries a phone number.
class ContactPickResult {
  const ContactPickResult._(this.name, this.dismissed, this.unavailable, this.error);
  const ContactPickResult.picked(String name) : this._(name, false, false, null);
  const ContactPickResult.dismissed() : this._(null, true, false, null);
  const ContactPickResult.unavailable([String? reason]) : this._(null, false, true, reason);
  final String? name;
  final bool dismissed;
  final bool unavailable;

  /// Why the picker could not be used. Diagnostic only: never contact data.
  final String? error;
}

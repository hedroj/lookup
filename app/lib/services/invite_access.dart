import 'package:flutter/foundation.dart';

/// Whether the server accepts this device. The router shows the invite screen when not.
class InviteAccess extends ChangeNotifier {
  String? _key;
  bool _denied = false;

  String? get key => _key;
  bool get denied => _denied;

  /// Sets the saved key when the app starts.
  void load(String? key) => _key = key;

  void accept(String key) {
    _key = key;
    _denied = false;
    notifyListeners();
  }

  /// Late answers to requests made with an earlier key are ignored.
  void refused(String? key) {
    if (key != _key || _denied) return;
    _denied = true;
    notifyListeners();
  }
}

final inviteAccess = InviteAccess();

/// The key from a whole invite link, or from just the key. Null if there is none.
String? inviteKeyFrom(String text) {
  final key = text.trim().split('/invite/').last;
  return RegExp(r'^[A-Za-z0-9_-]{20,}$').hasMatch(key) ? key : null;
}

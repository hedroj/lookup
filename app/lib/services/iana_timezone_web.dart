import 'dart:js_interop';

@JS('Intl.DateTimeFormat')
extension type _DateTimeFormat._(JSObject _) implements JSObject {
  external factory _DateTimeFormat();
  external _ResolvedOptions resolvedOptions();
}

extension type _ResolvedOptions._(JSObject _) implements JSObject {
  external String get timeZone;
}

String? ianaTimeZone() {
  try {
    final zone = _DateTimeFormat().resolvedOptions().timeZone;
    if (zone.isEmpty) return null;
    return zone;
  } catch (_) {
    return DateTime.now().timeZoneName;
  }
}

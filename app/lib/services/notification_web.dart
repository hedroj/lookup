// ignore_for_file: deprecated_member_use, avoid_web_libraries_in_flutter

import 'dart:html' as html;

class NotificationService {
  NotificationService._();
  static final instance = NotificationService._();

  Future<void> init() async {
    try {
      if (html.Notification.supported && html.Notification.permission == 'default') {
        await html.Notification.requestPermission();
      }
    } catch (_) {}
  }

  Future<void> show(String title, String body) async {
    try {
      if (html.Notification.supported && html.Notification.permission == 'granted') {
        html.Notification(title, body: body);
      }
    } catch (_) {}
  }
}

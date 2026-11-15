import 'dart:convert';

import 'package:flutter/services.dart';

import '../parsing/notification_parser.dart';

/// Talks to the native Android notification listener
/// (android/app/src/main/kotlin/.../PaymentNotificationListener.kt).
class CaptureChannel {
  static const _ch = MethodChannel('kira/capture');

  /// Called when a new notification arrives while the app is open.
  void onNewCapture(void Function() handler) {
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'captured') handler();
    });
  }

  /// Whether the person has allowed notification access in Android settings.
  Future<bool> isEnabled() async {
    try {
      return await _ch.invokeMethod<bool>('isEnabled') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Opens Android's "Notification access" settings page.
  Future<void> openSettings() async {
    try {
      await _ch.invokeMethod('openSettings');
    } on PlatformException {
      // Some phones hide the page; the Settings screen explains the manual path.
    }
  }

  /// Takes every notification captured since the last call.
  Future<List<RawNotification>> drain() async {
    try {
      final s = await _ch.invokeMethod<String>('drain');
      if (s == null || s.isEmpty) return const [];
      return (jsonDecode(s) as List)
          .whereType<Map<String, dynamic>>()
          .map(RawNotification.fromJson)
          .toList();
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }
}

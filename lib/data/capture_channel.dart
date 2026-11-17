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

  /// Whether Android is actually running Kira's listener right now. Access can be
  /// on while the phone has dropped the listener (Honor, Huawei, Xiaomi and
  /// others do this to save battery), and then nothing is captured.
  Future<bool> isConnected() async {
    try {
      return await _ch.invokeMethod<bool>('isConnected') ?? true;
    } on PlatformException {
      return true;
    } on MissingPluginException {
      return true;
    }
  }

  /// Asks Android to start the listener again. Returns whether it is running.
  Future<bool> reconnect() async {
    try {
      return await _ch.invokeMethod<bool>('reconnect') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return true;
    }
  }

  /// The phone maker, e.g. "HONOR" or "Xiaomi", to show the right keep-running steps.
  Future<String> manufacturer() async {
    try {
      return await _ch.invokeMethod<String>('manufacturer') ?? '';
    } on PlatformException {
      return '';
    } on MissingPluginException {
      return '';
    }
  }

  /// Opens the phone's page for letting Kira run in the background (Honor's
  /// "App launch"), or Kira's app info page on other phones.
  Future<void> openBackgroundSettings() async {
    try {
      await _ch.invokeMethod('openBackgroundSettings');
    } on PlatformException {
      // The keep-running screen lists the manual path.
    } on MissingPluginException {
      // Not on Android.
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

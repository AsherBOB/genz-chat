import 'dart:io';
import 'package:flutter/services.dart';

class ScreenGuard {
  static const _channel = MethodChannel('com.gnz.app/screen_guard');
  static bool _isEnabled = false;

  static bool get isEnabled => _isEnabled;

  static Future<void> enable() async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod<bool>('enable');
    _isEnabled = true;
  }

  static Future<void> disable() async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod<bool>('disable');
    _isEnabled = false;
  }
}

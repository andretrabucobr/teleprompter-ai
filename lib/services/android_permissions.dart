import 'dart:io';
import 'package:flutter/services.dart';

/// Android checks actual OS permissions; no cached grant is trusted.
class AndroidPermissions {
  static const _channel = MethodChannel('flowtext/permissions');
  static Future<Map<String, dynamic>?> status() async {
    if (!Platform.isAndroid) return null;
    try { return await _channel.invokeMapMethod<String, dynamic>('status'); }
    catch (_) { return null; }
  }

  static Future<void> initialRequest({required bool request}) async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod<void>(request ? 'requestInitial' : 'skipInitial');
  }
}

import 'package:flutter/services.dart';

/// Talks to the Android window of the app.
class WindowService {
  static const channel = MethodChannel('ghosthub/window');

  /// Hides the app in recent apps, which also blocks screenshots.
  static Future<void> setHidden(bool hidden) async {
    try {
      await channel.invokeMethod<void>('setHidden', hidden);
    } catch (_) {
      // Other platforms do not offer this.
    }
  }
}

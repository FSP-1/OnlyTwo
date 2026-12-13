import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class SensitiveClipboard {
  static const channel = MethodChannel('onlytwo/sensitive_clipboard');

  static Future<void> copy(String text) {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return channel.invokeMethod<void>('copy', text);
    }
    return Clipboard.setData(ClipboardData(text: text));
  }
}

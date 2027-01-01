import 'package:flutter/services.dart';

/// Android paylaş menüsünden gelen metni alır (bkz. MainActivity.kt).
class ShareChannel {
  static const _channel = MethodChannel('ilan_takip/share');

  /// Uygulama bir paylaşımla açıldıysa paylaşılan metin.
  static Future<String?> initialText() async {
    try {
      return await _channel.invokeMethod<String>('getInitialText');
    } on MissingPluginException {
      return null; // paylaşım eklentisi henüz olmayan platform (iOS)
    }
  }

  /// Uygulama açıkken gelen paylaşımlar.
  static void listen(void Function(String text) onText) {
    _channel.setMethodCallHandler((call) async {
      final args = call.arguments;
      if (call.method == 'onSharedText' && args is String) onText(args);
    });
  }
}

package com.ilantakip.ilan_takip

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Paylaş menüsünden gelen metni (ilan ya da arama linki) Flutter tarafına iletir.
 * Uygulama paylaşımla açıldıysa metin, Flutter hazır olup isteyene kadar bekletilir.
 */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var pendingText: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // Sistem etkinliği yeniden kurarken aynı paylaşımı ikinci kez işlemeyelim.
        if (savedInstanceState == null) pendingText = sharedText(intent)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ilan_takip/share").also {
            it.setMethodCallHandler { call, result ->
                if (call.method == "getInitialText") {
                    result.success(pendingText)
                    pendingText = null
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val text = sharedText(intent) ?: return
        val ch = channel
        if (ch == null) pendingText = text else ch.invokeMethod("onSharedText", text)
    }

    private fun sharedText(intent: Intent?): String? {
        if (intent == null || intent.action != Intent.ACTION_SEND) return null
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return null
        if (intent.type?.startsWith("text/") != true) return null
        return intent.getStringExtra(Intent.EXTRA_TEXT)
    }
}

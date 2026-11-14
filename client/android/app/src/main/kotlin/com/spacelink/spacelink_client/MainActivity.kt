package com.spacelink.spacelink_client

import io.flutter.embedding.android.FlutterActivity
import android.view.WindowManager
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var videoDecoder: VideoDecoderPlugin? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        videoDecoder = VideoDecoderPlugin(flutterEngine.renderer, flutterEngine.dartExecutor.binaryMessenger)

        // Keep the display on while a session is open (client/lib/platform/system_services.dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "spacelink/system").setMethodCallHandler { call, result ->
            if (call.method == "keepScreenOn") {
                val on = call.argument<Boolean>("on") ?: false
                runOnUiThread {
                    if (on) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                }
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        videoDecoder?.dispose()
        videoDecoder = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}

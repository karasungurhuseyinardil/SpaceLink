package com.spacelink.spacelink_client

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var videoDecoder: VideoDecoderPlugin? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        videoDecoder = VideoDecoderPlugin(flutterEngine.renderer, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        videoDecoder?.dispose()
        videoDecoder = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}

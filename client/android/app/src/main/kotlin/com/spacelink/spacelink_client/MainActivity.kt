package com.spacelink.spacelink_client

import io.flutter.embedding.android.FlutterActivity
import android.os.Build
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var videoDecoder: VideoDecoderPlugin? = null
    private var share: ScreenSharePlugin? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        videoDecoder = VideoDecoderPlugin(flutterEngine.renderer, flutterEngine.dartExecutor.binaryMessenger)
        share = ScreenSharePlugin(this, flutterEngine.dartExecutor.binaryMessenger)

        // Keep the display on while a session is open (client/lib/platform/system_services.dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "spacelink/system").setMethodCallHandler { call, result ->
            if (call.method == "saveImage") {
                val bytes = call.argument<ByteArray>("bytes")
                val name = call.argument<String>("name") ?: "SpaceLink.png"
                if (bytes == null) {
                    result.error("bad_args", "saveImage needs bytes", null)
                } else {
                    try {
                        result.success(saveImage(bytes, name))
                    } catch (e: Exception) {
                        result.error("save_failed", e.message, null)
                    }
                }
            } else if (call.method == "deviceName") {
                // The name the user gave the phone ("Ardil's S10+"), else the model.
                val name = Settings.Global.getString(contentResolver, Settings.Global.DEVICE_NAME)
                result.success(if (name.isNullOrBlank()) Build.MODEL else name)
            } else if (call.method == "keepScreenOn") {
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

    /** Saves a PNG to the gallery under Pictures/SpaceLink and returns where. */
    private fun saveImage(bytes: ByteArray, name: String): String {
        val values = android.content.ContentValues().apply {
            put(android.provider.MediaStore.Images.Media.DISPLAY_NAME, name)
            put(android.provider.MediaStore.Images.Media.MIME_TYPE, "image/png")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                put(android.provider.MediaStore.Images.Media.RELATIVE_PATH, "Pictures/SpaceLink")
                put(android.provider.MediaStore.Images.Media.IS_PENDING, 1)
            }
        }
        val resolver = contentResolver
        val uri = resolver.insert(android.provider.MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
            ?: throw IllegalStateException("The gallery refused the picture.")
        resolver.openOutputStream(uri)!!.use { it.write(bytes) }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            values.clear()
            values.put(android.provider.MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
        }
        return "Pictures/SpaceLink/$name"
    }

    @Deprecated("Activity results still arrive here for FlutterActivity.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: android.content.Intent?) {
        if (share?.onActivityResult(requestCode, resultCode, data) != true) {
            @Suppress("DEPRECATION") super.onActivityResult(requestCode, resultCode, data)
        }
    }

    /** Back on the last screen: while this phone is shared, go to the background instead of
     * closing, so the host (in this app's Dart code) keeps running. */
    override fun popSystemNavigator(): Boolean {
        if (share?.sharing == true) {
            moveTaskToBack(true)
            return true
        }
        return super.popSystemNavigator()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        videoDecoder?.dispose()
        videoDecoder = null
        // The host server lived in this engine: without it, capturing is pointless.
        ScreenCaptureService.running?.stopCapture()
        share?.dispose()
        share = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}

package com.spacelink.spacelink_client

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * The `spacelink/share` channels: this phone as a SpaceLink host. The server
 * and protocol are in Dart (client/lib/host/); this side captures and encodes
 * the screen ([ScreenCaptureService]), applies input ([ControlService]) and
 * makes the TLS certificate ([HostCertificate]).
 *
 * Methods: certificate({hostId}) -> {cert, key}; start({maxSize, fps, bitrateKbps}) -> bool (false: the user
 * refused); stop(); keyFrame(); controlAvailable() -> bool; openControlSettings(); input({session, event});
 * release({session}); setSharing({on}).
 * Events (spacelink/share/events): {type: format, width, height, fps, bitrateKbps}, {type: frame, data, key, timeUs},
 * {type: stopped, reason}, {type: control, available}.
 * The Dart side is client/lib/platform/android_share.dart.
 */
class ScreenSharePlugin(private val activity: Activity, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler, ScreenCaptureService.Listener {

    companion object {
        const val CAPTURE_REQUEST = 4780
    }

    private val main = Handler(Looper.getMainLooper())
    private var events: EventChannel.EventSink? = null
    private var pendingStart: MethodChannel.Result? = null
    private var pendingOptions: Triple<Int, Int, Int> = Triple(1280, 30, 6000)

    /** While sharing, leaving the app with Back keeps it running instead of closing it. */
    var sharing = false
        private set

    init {
        MethodChannel(messenger, "spacelink/share").setMethodCallHandler(this)
        EventChannel(messenger, "spacelink/share/events").setStreamHandler(this)
        ControlService.onAvailabilityChanged = {
            main.post { events?.success(mapOf("type" to "control", "available" to (ControlService.instance != null))) }
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "certificate" -> {
                val hostId = call.argument<String>("hostId")
                if (hostId.isNullOrEmpty()) {
                    result.error("bad_args", "certificate needs hostId", null)
                    return
                }
                Thread {
                    try {
                        val (cert, key) = HostCertificate.load(activity, hostId)
                        main.post { result.success(mapOf("cert" to cert, "key" to key)) }
                    } catch (e: Exception) {
                        main.post { result.error("certificate_failed", e.message, null) }
                    }
                }.start()
            }
            "start" -> {
                if (pendingStart != null) {
                    result.error("busy", "A capture request is already open.", null)
                    return
                }
                pendingOptions = Triple(
                    call.argument<Int>("maxSize") ?: 1280,
                    call.argument<Int>("fps") ?: 30,
                    call.argument<Int>("bitrateKbps") ?: 6000,
                )
                if (Build.VERSION.SDK_INT >= 33 &&
                    activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                ) {
                    // The sharing notification; capture works without it, it just stays hidden.
                    activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), CAPTURE_REQUEST + 1)
                }
                pendingStart = result
                val manager = activity.getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
                activity.startActivityForResult(manager.createScreenCaptureIntent(), CAPTURE_REQUEST)
            }
            "stop" -> {
                ScreenCaptureService.running?.stopCapture()
                activity.stopService(Intent(activity, ScreenCaptureService::class.java))
                sharing = false
                result.success(null)
            }
            "keyFrame" -> {
                ScreenCaptureService.running?.requestKeyFrame()
                result.success(null)
            }
            "controlAvailable" -> result.success(ControlService.instance != null)
            "openControlSettings" -> {
                activity.startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                result.success(null)
            }
            "input" -> {
                val session = call.argument<Int>("session") ?: 0
                val event = call.argument<Map<String, Any?>>("event")
                if (event != null) ControlService.instance?.handle(session, event)
                result.success(null)
            }
            "release" -> {
                ControlService.instance?.release(call.argument<Int>("session") ?: 0)
                result.success(null)
            }
            "setSharing" -> {
                sharing = call.argument<Boolean>("on") ?: false
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /** From MainActivity: the answer to the screen capture prompt. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != CAPTURE_REQUEST) return false
        val result = pendingStart ?: return true
        pendingStart = null
        if (resultCode != Activity.RESULT_OK || data == null) {
            result.success(false)
            return true
        }
        ScreenCaptureService.listener = this
        val (maxSize, fps, bitrate) = pendingOptions
        val intent = Intent(activity, ScreenCaptureService::class.java)
            .putExtra(ScreenCaptureService.EXTRA_RESULT_CODE, resultCode)
            .putExtra(ScreenCaptureService.EXTRA_RESULT_DATA, data)
            .putExtra(ScreenCaptureService.EXTRA_MAX_SIZE, maxSize)
            .putExtra(ScreenCaptureService.EXTRA_FPS, fps)
            .putExtra(ScreenCaptureService.EXTRA_BITRATE, bitrate)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) activity.startForegroundService(intent) else activity.startService(intent)
        sharing = true
        result.success(true)
        return true
    }

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) {
        events = sink
    }

    override fun onCancel(arguments: Any?) {
        events = null
    }

    override fun onFormat(width: Int, height: Int, fps: Int, bitrateKbps: Int) = main.post {
        events?.success(mapOf("type" to "format", "width" to width, "height" to height, "fps" to fps, "bitrateKbps" to bitrateKbps))
    }.let { }

    override fun onFrame(data: ByteArray, key: Boolean, timeUs: Long) = main.post {
        events?.success(mapOf("type" to "frame", "data" to data, "key" to key, "timeUs" to timeUs))
    }.let { }

    override fun onStopped(reason: String) = main.post {
        sharing = false
        events?.success(mapOf("type" to "stopped", "reason" to reason))
    }.let { }

    fun dispose() {
        if (ScreenCaptureService.listener === this) ScreenCaptureService.listener = null
        ControlService.onAvailabilityChanged = null
        events = null
    }
}

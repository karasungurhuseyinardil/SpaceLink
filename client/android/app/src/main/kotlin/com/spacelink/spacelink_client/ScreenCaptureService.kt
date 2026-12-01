package com.spacelink.spacelink_client

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.util.DisplayMetrics
import android.view.Display
import android.view.Surface

/**
 * Captures this phone's screen with MediaProjection and encodes it to H.264
 * (Baseline, key frames with SPS/PPS) for the phone host in Dart
 * (client/lib/host/). Runs as a foreground service, which Android requires
 * for screen capture and which keeps the app alive while it is in the background.
 * The picture follows the phone's rotation: the encoder is rebuilt and the
 * virtual display resized, and [Listener.onFormat] announces the new size.
 */
class ScreenCaptureService : Service() {

    interface Listener {
        fun onFormat(width: Int, height: Int, fps: Int, bitrateKbps: Int)
        fun onFrame(data: ByteArray, key: Boolean, timeUs: Long)
        fun onStopped(reason: String)
    }

    companion object {
        const val EXTRA_RESULT_CODE = "resultCode"
        const val EXTRA_RESULT_DATA = "resultData"
        const val EXTRA_MAX_SIZE = "maxSize"
        const val EXTRA_FPS = "fps"
        const val EXTRA_BITRATE = "bitrateKbps"
        private const val CHANNEL_ID = "spacelink_share"
        private const val NOTIFICATION_ID = 47800

        @Volatile var listener: Listener? = null
        @Volatile var running: ScreenCaptureService? = null
    }

    private val thread = HandlerThread("SpaceLinkCapture").also { it.start() }
    private val handler = Handler(thread.looper)
    private var projection: MediaProjection? = null
    private var display: VirtualDisplay? = null
    private var encoder: MediaCodec? = null
    private var codecConfig: ByteArray? = null
    private var maxSize = 1280
    private var fps = 30
    private var bitrateKbps = 6000
    private var width = 0
    private var height = 0
    private var displayListener: DisplayManager.DisplayListener? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null) {
            stopSelf()
            return START_NOT_STICKY
        }
        val notification = buildNotification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION)
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }

        val resultCode = intent.getIntExtra(EXTRA_RESULT_CODE, 0)
        val data: Intent? = if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableExtra(EXTRA_RESULT_DATA, Intent::class.java)
        } else {
            @Suppress("DEPRECATION") intent.getParcelableExtra(EXTRA_RESULT_DATA)
        }
        maxSize = intent.getIntExtra(EXTRA_MAX_SIZE, maxSize)
        fps = intent.getIntExtra(EXTRA_FPS, fps)
        bitrateKbps = intent.getIntExtra(EXTRA_BITRATE, bitrateKbps)

        handler.post {
            try {
                val manager = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
                val started = manager.getMediaProjection(resultCode, data ?: throw IllegalStateException("No capture permission."))
                    ?: throw IllegalStateException("Screen capture was not allowed.")
                projection = started
                started.registerCallback(object : MediaProjection.Callback() {
                    // The user ended sharing from the system (status bar chip, lock).
                    override fun onStop() {
                        handler.post { shutDown("projection_stopped") }
                    }
                }, handler)
                running = this
                startCapture(started)
                watchRotation()
            } catch (e: Exception) {
                shutDown(e.message ?: "capture_failed")
            }
        }
        return START_NOT_STICKY
    }

    /** Asks the encoder for a key frame (a new viewer, a decoder that lost its way). */
    fun requestKeyFrame() {
        handler.post {
            encoder?.setParameters(Bundle().apply { putInt(MediaCodec.PARAMETER_KEY_REQUEST_SYNC_FRAME, 0) })
        }
    }

    fun stopCapture() = handler.post { shutDown("stopped") }

    override fun onDestroy() {
        handler.post { release() }
        thread.quitSafely()
        if (running === this) running = null
        super.onDestroy()
    }

    private fun realSize(): Pair<Int, Int> {
        val manager = getSystemService(Context.DISPLAY_SERVICE) as DisplayManager
        val metrics = DisplayMetrics()
        @Suppress("DEPRECATION") manager.getDisplay(Display.DEFAULT_DISPLAY).getRealMetrics(metrics)
        return metrics.widthPixels to metrics.heightPixels
    }

    private fun density(): Int = resources.displayMetrics.densityDpi

    /** Picture size: the screen scaled so its longer side is at most [maxSize], in multiples of 16. */
    private fun pictureSize(): Pair<Int, Int> {
        val (w, h) = realSize()
        val scale = minOf(1.0, maxSize.toDouble() / maxOf(w, h))
        fun align(v: Double) = maxOf(16, ((v / 16).toInt()) * 16)
        return align(w * scale) to align(h * scale)
    }

    private fun startCapture(projection: MediaProjection) {
        val (w, h) = pictureSize()
        val surface = startEncoder(w, h)
        display = projection.createVirtualDisplay(
            "SpaceLink", w, h, density(),
            DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR, surface, null, handler,
        )
    }

    private fun startEncoder(w: Int, h: Int): Surface {
        width = w
        height = h
        codecConfig = null
        val format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, w, h).apply {
            setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface)
            setInteger(MediaFormat.KEY_BIT_RATE, bitrateKbps * 1000)
            setInteger(MediaFormat.KEY_FRAME_RATE, fps)
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 5)
            setInteger(MediaFormat.KEY_PROFILE, MediaCodecInfo.CodecProfileLevel.AVCProfileBaseline)
            setInteger(MediaFormat.KEY_LEVEL, MediaCodecInfo.CodecProfileLevel.AVCLevel41)
            // A still screen sends no pictures; repeating the last one now and then lets a
            // viewer that joins (or asks for a key frame) get a picture without waiting for a change.
            setLong(MediaFormat.KEY_REPEAT_PREVIOUS_FRAME_AFTER, 250_000)
            setInteger(MediaFormat.KEY_PRIORITY, 0)
        }
        val codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
        codec.setCallback(object : MediaCodec.Callback() {
            override fun onInputBufferAvailable(codec: MediaCodec, index: Int) {}

            override fun onOutputBufferAvailable(codec: MediaCodec, index: Int, info: MediaCodec.BufferInfo) {
                if (codec !== encoder) return
                val buffer = try { codec.getOutputBuffer(index) } catch (e: IllegalStateException) { null } ?: return
                val bytes = ByteArray(info.size)
                buffer.position(info.offset)
                buffer.get(bytes, 0, info.size)
                codec.releaseOutputBuffer(index, false)
                if (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0) {
                    codecConfig = bytes // SPS and PPS
                    return
                }
                if (bytes.isEmpty()) return
                val key = info.flags and MediaCodec.BUFFER_FLAG_KEY_FRAME != 0
                // Every key frame carries SPS and PPS (docs/PROTOCOL.md), so a decoder can start there.
                val config = codecConfig
                val data = if (key && config != null) config + bytes else bytes
                listener?.onFrame(data, key, info.presentationTimeUs)
            }

            override fun onError(codec: MediaCodec, e: MediaCodec.CodecException) {
                if (codec === encoder) handler.post { shutDown("encoder_failed") }
            }

            override fun onOutputFormatChanged(codec: MediaCodec, format: MediaFormat) {}
        }, handler)
        codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        val surface = codec.createInputSurface()
        codec.start()
        encoder = codec
        listener?.onFormat(w, h, fps, bitrateKbps)
        return surface
    }

    /** Rotation: a new encoder at the new shape, and the same virtual display resized onto it
     * (Android 14 allows one virtual display per MediaProjection). */
    private fun watchRotation() {
        val manager = getSystemService(Context.DISPLAY_SERVICE) as DisplayManager
        val watcher = object : DisplayManager.DisplayListener {
            override fun onDisplayAdded(displayId: Int) {}
            override fun onDisplayRemoved(displayId: Int) {}
            override fun onDisplayChanged(displayId: Int) {
                if (displayId != Display.DEFAULT_DISPLAY) return
                val (w, h) = pictureSize()
                val virtual = display ?: return
                if (w == width && h == height) return
                virtual.surface = null
                val old = encoder
                encoder = null
                try {
                    old?.stop()
                } catch (_: Exception) {
                }
                old?.release()
                val surface = startEncoder(w, h)
                virtual.resize(w, h, density())
                virtual.surface = surface
            }
        }
        displayListener = watcher
        manager.registerDisplayListener(watcher, handler)
    }

    private fun shutDown(reason: String) {
        val wasRunning = projection != null || encoder != null
        release()
        if (running === this) running = null
        if (wasRunning || reason != "stopped") listener?.onStopped(reason)
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun release() {
        displayListener?.let { (getSystemService(Context.DISPLAY_SERVICE) as DisplayManager).unregisterDisplayListener(it) }
        displayListener = null
        display?.release()
        display = null
        encoder?.let {
            encoder = null
            try {
                it.stop()
            } catch (_: Exception) {
            }
            it.release()
        }
        projection?.let {
            projection = null
            it.stop()
        }
    }

    private fun buildNotification(): Notification {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, getString(R.string.share_channel), NotificationManager.IMPORTANCE_LOW),
            )
        }
        val open = PendingIntent.getActivity(
            this, 0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Notification.Builder(this, CHANNEL_ID)
        else @Suppress("DEPRECATION") Notification.Builder(this)
        return builder
            .setSmallIcon(R.drawable.ic_share_notification)
            .setContentTitle(getString(R.string.share_notification_title))
            .setContentText(getString(R.string.share_notification_text))
            .setContentIntent(open)
            .setOngoing(true)
            .build()
    }
}

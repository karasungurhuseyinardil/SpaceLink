package com.spacelink.spacelink_client

import android.media.MediaCodec
import android.media.MediaFormat
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry

/**
 * The `spacelink/video` method channel on Android: decodes the host's H.264
 * stream with MediaCodec straight into a Flutter texture surface.
 * Methods: start({width, height}) -> textureId, decode({data, key, timeUs}) -> accepted, stop().
 * Calls to Dart: pictureLost() when Flutter gave the texture a new, empty surface;
 * bufferSize({width, height, visibleWidth, visibleHeight}) when the decoder's output is known.
 * The Dart side is client/lib/platform/channel_video_decoder.dart.
 */
class VideoDecoderPlugin(private val textures: TextureRegistry, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, "spacelink/video").also { it.setMethodCallHandler(this) }
    private var decoder: Decoder? = null
    private val main = Handler(Looper.getMainLooper())

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> {
                val width = call.argument<Int>("width")
                val height = call.argument<Int>("height")
                if (width == null || height == null) {
                    result.error("bad_args", "start needs width and height", null)
                    return
                }
                decoder?.release()
                decoder = null
                try {
                    val started = Decoder(
                        textures, width, height,
                        onPictureLost = { main.post { channel.invokeMethod("pictureLost", null) } },
                        onBufferSize = { size -> main.post { channel.invokeMethod("bufferSize", size) } },
                    )
                    decoder = started
                    result.success(started.textureId)
                } catch (e: Exception) {
                    result.error("decoder_failed", e.message, null)
                }
            }
            "decode" -> {
                val data = call.argument<ByteArray>("data")
                val key = call.argument<Boolean>("key") ?: false
                val timeUs = (call.argument<Number>("timeUs") ?: 0).toLong()
                val current = decoder
                result.success(current != null && data != null && current.enqueue(data, key, timeUs))
            }
            "stop" -> {
                decoder?.release()
                decoder = null
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        decoder?.release()
        decoder = null
    }
}

/** One MediaCodec session rendering into a Flutter surface, fed from a small queue. */
private class Decoder(
    textures: TextureRegistry,
    width: Int,
    height: Int,
    private val onPictureLost: () -> Unit,
    private val onBufferSize: (Map<String, Int>) -> Unit,
) {
    private class Frame(val data: ByteArray, val key: Boolean, val timeUs: Long)

    private val producer = textures.createSurfaceProducer()
    private val thread = HandlerThread("spacelink-decoder").apply { start() }
    private val codec = MediaCodec.createDecoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
    private val lock = Any()
    private val freeInputs = ArrayDeque<Int>()
    private val pending = ArrayDeque<Frame>()
    private var waitingForKey = true
    private var failed = false
    private var released = false

    /** False while Flutter has taken the surface away; decoded pictures are then not drawn. */
    @Volatile private var surfaceReady = true
    private val handler = Handler(thread.looper)

    val textureId: Long get() = producer.id()

    init {
        producer.setSize(width, height)
        val format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, width, height).apply {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                setInteger(MediaFormat.KEY_LOW_LATENCY, 1)
            }
            setInteger(MediaFormat.KEY_PRIORITY, 0) // real time
        }
        codec.setCallback(object : MediaCodec.Callback() {
            override fun onInputBufferAvailable(codec: MediaCodec, index: Int) {
                synchronized(lock) {
                    freeInputs.addLast(index)
                    feed()
                }
            }

            override fun onOutputBufferAvailable(codec: MediaCodec, index: Int, info: MediaCodec.BufferInfo) {
                // Show every picture as soon as it is decoded; the stream has no B-frames.
                try {
                    codec.releaseOutputBuffer(index, surfaceReady)
                } catch (e: IllegalStateException) {
                    synchronized(lock) { failed = true }
                }
            }

            override fun onError(codec: MediaCodec, e: MediaCodec.CodecException) {
                synchronized(lock) { failed = true }
            }

            override fun onOutputFormatChanged(codec: MediaCodec, format: MediaFormat) {
                // Buffers are padded to whole macroblocks (1080 rows decode as 1088).
                // The texture shows the whole buffer, padding included, so the Dart
                // side enlarges it and clips to the picture.
                val bufferWidth = format.getInteger(MediaFormat.KEY_WIDTH)
                val bufferHeight = format.getInteger(MediaFormat.KEY_HEIGHT)
                fun cropped(low: String, high: String, whole: Int) =
                    if (format.containsKey(low) && format.containsKey(high)) format.getInteger(high) - format.getInteger(low) + 1 else whole
                onBufferSize(
                    mapOf(
                        "width" to bufferWidth,
                        "height" to bufferHeight,
                        "visibleWidth" to cropped("crop-left", "crop-right", bufferWidth),
                        "visibleHeight" to cropped("crop-top", "crop-bottom", bufferHeight),
                    )
                )
            }
        }, handler)

        // Flutter may replace the texture's surface while the app runs (system
        // bars shown or hidden, the window resized, memory trimmed). The codec
        // keeps decoding; its output moves to the new surface. Without this the
        // picture went black after a tap on a phone while frames kept coming.
        producer.setCallback(object : TextureRegistry.SurfaceProducer.Callback {
            override fun onSurfaceAvailable() {
                handler.post {
                    synchronized(lock) { if (released) return@post }
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            codec.setOutputSurface(producer.surface)
                            surfaceReady = true
                            // The new surface is empty until the next picture; a still
                            // host screen sends none (the picture stayed black until the
                            // host's mouse moved). Ask for a key frame.
                            onPictureLost()
                        } else {
                            synchronized(lock) { failed = true }
                        }
                    } catch (e: Exception) {
                        synchronized(lock) { failed = true }
                    }
                }
            }

            override fun onSurfaceCleanup() {
                surfaceReady = false
            }
        })

        codec.configure(format, producer.surface, null, 0)
        codec.start()
    }

    /** False when the frame cannot be used; the Dart side then asks the host for a key frame. */
    fun enqueue(data: ByteArray, key: Boolean, timeUs: Long): Boolean = synchronized(lock) {
        if (released) return false
        if (failed) {
            failed = false
            waitingForKey = true
            pending.clear()
            return false
        }
        if (waitingForKey && !key) return true // skip until a key frame; it is already asked for
        if (pending.size >= MAX_PENDING) {
            waitingForKey = true
            pending.clear()
            return false
        }
        waitingForKey = false
        pending.addLast(Frame(data, key, timeUs))
        feed()
        true
    }

    /** Must be called holding [lock]. */
    private fun feed() {
        while (!released && freeInputs.isNotEmpty() && pending.isNotEmpty()) {
            val index = freeInputs.removeFirst()
            val frame = pending.removeFirst()
            try {
                val buffer = codec.getInputBuffer(index) ?: continue
                buffer.clear()
                buffer.put(frame.data)
                codec.queueInputBuffer(index, 0, frame.data.size, frame.timeUs, if (frame.key) MediaCodec.BUFFER_FLAG_KEY_FRAME else 0)
            } catch (e: IllegalStateException) {
                failed = true
                return
            }
        }
    }

    fun release() {
        synchronized(lock) {
            if (released) return
            released = true
            pending.clear()
            freeInputs.clear()
        }
        try {
            codec.stop()
        } catch (e: IllegalStateException) {
            // Already stopped by an error.
        }
        codec.release()
        producer.release()
        thread.quitSafely()
    }

    companion object {
        const val MAX_PENDING = 8
    }
}

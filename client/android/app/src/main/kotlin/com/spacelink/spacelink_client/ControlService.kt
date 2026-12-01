package com.spacelink.spacelink_client

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.content.Context
import android.graphics.Path
import android.hardware.display.DisplayManager
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.util.DisplayMetrics
import android.view.Display
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo

/**
 * Lets viewers control this phone. Android allows no app to inject touches
 * into others; an accessibility service the user switches on in Settings may
 * perform gestures, global actions (back, home) and type into the focused field.
 *
 * Touches are collected until every finger of a gesture is up and then
 * played back as one gesture (taps, long presses, swipes and pinches work;
 * a drag shows its effect when the finger lifts).
 */
class ControlService : AccessibilityService() {

    companion object {
        @Volatile var instance: ControlService? = null
        var onAvailabilityChanged: (() -> Unit)? = null
        private const val MOUSE_POINTER = 100
    }

    private class Point(val x: Float, val y: Float)

    private class Stroke(val start: Long) {
        val points = mutableListOf<Point>()
        var end: Long = -1
    }

    private class Gesture(val start: Long) {
        val strokes = mutableMapOf<Int, Stroke>()
        val finished = mutableListOf<Stroke>()
    }

    private val gestures = mutableMapOf<Int, Gesture>()
    private var mouseX = 0f
    private var mouseY = 0f
    private var mouseDown = false

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
        onAvailabilityChanged?.invoke()
    }

    override fun onUnbind(intent: android.content.Intent?): Boolean {
        instance = null
        onAvailabilityChanged?.invoke()
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        if (instance === this) instance = null
        onAvailabilityChanged?.invoke()
        super.onDestroy()
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {}

    override fun onInterrupt() {}

    /** One InputEvent from a viewer (docs/PROTOCOL.md "Input"), already allowed by the host. */
    fun handle(session: Int, event: Map<String, Any?>) {
        val kind = event["kind"] as? String ?: return
        val device = event["device"] as? String ?: ""
        val action = event["action"] as? String ?: ""
        val id = (event["pointerId"] as? Number)?.toInt() ?: 0
        val (x, y) = toScreen((event["x"] as? Number)?.toInt() ?: 0, (event["y"] as? Number)?.toInt() ?: 0)
        val buttons = (event["buttons"] as? Number)?.toInt() ?: 0
        when (kind) {
            "pointer" -> when (device) {
                "touch", "pen" -> when (action) {
                    "down" -> down(session, id, x, y)
                    "move" -> move(session, id, x, y)
                    "up" -> up(session, id, x, y)
                    "cancel" -> release(session)
                }
                "mouse" -> {
                    mouseX = x
                    mouseY = y
                    val left = buttons and 1 != 0
                    when {
                        action == "cancel" -> { mouseDown = false; release(session) }
                        left && !mouseDown -> { mouseDown = true; down(session, MOUSE_POINTER, x, y) }
                        left -> move(session, MOUSE_POINTER, x, y)
                        mouseDown -> { mouseDown = false; up(session, MOUSE_POINTER, x, y) }
                    }
                }
            }
            "button" -> if (buttons == 1) {
                if (action == "down" && !mouseDown) { mouseDown = true; down(session, MOUSE_POINTER, mouseX, mouseY) }
                if (action == "up" && mouseDown) { mouseDown = false; up(session, MOUSE_POINTER, mouseX, mouseY) }
            } else if (buttons == 2 && action == "up") {
                performGlobalAction(GLOBAL_ACTION_BACK) // right click: back, as on many Android mice
            }
            "wheel" -> scroll((event["deltaX"] as? Number)?.toInt() ?: 0, (event["deltaY"] as? Number)?.toInt() ?: 0)
            "key" -> if (action == "down") key(event["code"] as? String ?: "")
            "text" -> type(event["text"] as? String ?: "")
        }
    }

    /** Drops what [session] still held. */
    fun release(session: Int) {
        gestures.remove(session)
        mouseDown = false
    }

    private fun toScreen(x: Int, y: Int): Pair<Float, Float> {
        val manager = getSystemService(Context.DISPLAY_SERVICE) as DisplayManager
        val metrics = DisplayMetrics()
        @Suppress("DEPRECATION") manager.getDisplay(Display.DEFAULT_DISPLAY).getRealMetrics(metrics)
        val w = metrics.widthPixels - 1f
        val h = metrics.heightPixels - 1f
        return (x.coerceIn(0, 65535) / 65535f * w) to (y.coerceIn(0, 65535) / 65535f * h)
    }

    private fun down(session: Int, id: Int, x: Float, y: Float) {
        val now = SystemClock.uptimeMillis()
        val gesture = gestures.getOrPut(session) { Gesture(now) }
        if (gesture.strokes.size + gesture.finished.size >= GestureDescription.getMaxStrokeCount()) return
        gesture.strokes[id] = Stroke(now).also { it.points.add(Point(x, y)) }
    }

    private fun move(session: Int, id: Int, x: Float, y: Float) {
        val stroke = gestures[session]?.strokes?.get(id) ?: return
        val last = stroke.points.last()
        if (kotlin.math.abs(last.x - x) + kotlin.math.abs(last.y - y) >= 2f && stroke.points.size < 500) {
            stroke.points.add(Point(x, y))
        }
    }

    private fun up(session: Int, id: Int, x: Float, y: Float) {
        val gesture = gestures[session] ?: return
        val stroke = gesture.strokes.remove(id) ?: return
        stroke.points.add(Point(x, y))
        stroke.end = SystemClock.uptimeMillis()
        gesture.finished.add(stroke)
        if (gesture.strokes.isEmpty()) {
            gestures.remove(session)
            play(gesture)
        }
    }

    private fun play(gesture: Gesture) {
        val builder = GestureDescription.Builder()
        val limit = GestureDescription.getMaxGestureDuration()
        for (stroke in gesture.finished) {
            val path = Path()
            val first = stroke.points.first()
            path.moveTo(first.x, first.y)
            for (p in stroke.points.drop(1)) path.lineTo(p.x, p.y)
            // A path needs a segment; a tap is a line of (almost) no length.
            if (stroke.points.size == 1) path.lineTo(first.x + 0.5f, first.y)
            val start = (stroke.start - gesture.start).coerceIn(0, limit - 1)
            val duration = (stroke.end - stroke.start).coerceIn(1, limit - start)
            builder.addStroke(GestureDescription.StrokeDescription(path, start, duration))
        }
        dispatchGesture(builder.build(), null, null)
    }

    /** Wheel: a short swipe; positive deltaY (down) moves the content up, as a mouse wheel would. */
    private fun scroll(deltaX: Int, deltaY: Int) {
        val (w, h) = toScreen(65535, 65535)
        val x = if (mouseX > 0f || mouseY > 0f) mouseX else w / 2
        val y = if (mouseX > 0f || mouseY > 0f) mouseY else h / 2
        val dx = (-deltaX / 120f * w / 8).coerceIn(-w / 3, w / 3)
        val dy = (-deltaY / 120f * h / 8).coerceIn(-h / 3, h / 3)
        val path = Path().apply {
            moveTo(x, y)
            lineTo((x + dx).coerceIn(0f, w), (y + dy).coerceIn(0f, h))
        }
        dispatchGesture(GestureDescription.Builder().addStroke(GestureDescription.StrokeDescription(path, 0, 120)).build(), null, null)
    }

    private fun key(code: String) {
        when (code) {
            "Escape", "BrowserBack" -> performGlobalAction(GLOBAL_ACTION_BACK)
            "MetaLeft", "MetaRight", "BrowserHome" -> performGlobalAction(GLOBAL_ACTION_HOME)
            "ContextMenu" -> performGlobalAction(GLOBAL_ACTION_RECENTS)
            "Backspace" -> editFocused { it.dropLast(1) }
            "Enter", "NumpadEnter" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                focused()?.performAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_IME_ENTER.id)
            }
        }
    }

    private fun type(text: String) {
        if (text.isNotEmpty()) editFocused { it + text }
    }

    private fun focused(): AccessibilityNodeInfo? = rootInActiveWindow?.findFocus(AccessibilityNodeInfo.FOCUS_INPUT)

    /** Replaces the focused field's text (Android has no other way to type for another app). */
    private fun editFocused(change: (String) -> String) {
        val node = focused() ?: return
        if (!node.isEditable) return
        val current = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && node.isShowingHintText) "" else node.text?.toString() ?: ""
        val args = Bundle().apply {
            putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, change(current))
        }
        node.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args)
    }
}

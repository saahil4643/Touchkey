package com.touchkey.app.touchkey.services

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.graphics.Path
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.KeyEvent
import android.view.accessibility.AccessibilityEvent
import com.touchkey.app.touchkey.channels.TouchKeyMethodChannel
import java.util.concurrent.atomic.AtomicBoolean

class TouchKeyAccessibilityService : AccessibilityService() {

    companion object {
        @Volatile
        var instance: TouchKeyAccessibilityService? = null
            private set

        fun isRunning(): Boolean = instance != null
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val gestureInProgress = AtomicBoolean(false)
    private var currentContinuationStroke: GestureDescription.StrokeDescription? = null
    private var currentHoldX: Float = 0f
    private var currentHoldY: Float = 0f
    private var currentForegroundPackage: String = ""

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
        TouchKeyMethodChannel.emitEvent(
            mapOf(
                "type" to "accessibility_state",
                "enabled" to true
            )
        )
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event?.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
            val pkg = event.packageName?.toString() ?: return
            if (pkg != currentForegroundPackage) {
                currentForegroundPackage = pkg
                TouchKeyMethodChannel.emitEvent(
                    mapOf(
                        "type" to "foreground_app",
                        "packageName" to pkg
                    )
                )
            }
        }
    }

    override fun onInterrupt() {
        currentContinuationStroke = null
        gestureInProgress.set(false)
        TouchKeyMethodChannel.emitEvent(
            mapOf(
                "type" to "accessibility_interrupted"
            )
        )
    }

    override fun onDestroy() {
        super.onDestroy()
        if (instance === this) {
            instance = null
        }
        currentContinuationStroke = null
        gestureInProgress.set(false)
        TouchKeyMethodChannel.emitEvent(
            mapOf(
                "type" to "accessibility_state",
                "enabled" to false
            )
        )
    }

    override fun onKeyEvent(event: KeyEvent?): Boolean {
        if (event == null) return false
        if (!KeyboardInputService.isControllerActive()) {
            return false
        }
        val settings = com.touchkey.app.touchkey.TouchKeyStorage.loadSettings(applicationContext)
        if (settings.inputSource == "scrcpy") {
            return false
        }
        return KeyboardInputService.handleAndroidKeyEvent(applicationContext, event)
    }

    fun performTap(
        x: Float,
        y: Float,
        durationMs: Long = 60L,
        actionLabel: String = "tap",
        onResult: ((Boolean, String) -> Unit)? = null
    ) {
        val safeDuration = durationMs.coerceIn(20L, 5000L)
        val path = Path().apply { moveTo(x, y) }
        val stroke = GestureDescription.StrokeDescription(path, 0L, safeDuration)
        dispatchSingleStroke(stroke, actionLabel, onResult)
    }

    fun performLongPress(
        x: Float,
        y: Float,
        durationMs: Long = 600L,
        actionLabel: String = "longPress",
        onResult: ((Boolean, String) -> Unit)? = null
    ) {
        performTap(x, y, durationMs.coerceIn(300L, 5000L), actionLabel, onResult)
    }

    fun performSwipe(
        startX: Float,
        startY: Float,
        endX: Float,
        endY: Float,
        durationMs: Long = 220L,
        actionLabel: String = "swipe",
        onResult: ((Boolean, String) -> Unit)? = null
    ) {
        val safeDuration = durationMs.coerceIn(30L, 5000L)
        val path = Path().apply {
            moveTo(startX, startY)
            lineTo(endX, endY)
        }
        val stroke = GestureDescription.StrokeDescription(path, 0L, safeDuration)
        dispatchSingleStroke(stroke, actionLabel, onResult)
    }

    /**
     * Starts a press-and-hold gesture using API 26+ StrokeDescription continuation.
     * Note: Android's AccessibilityService.dispatchGesture cancels any prior ongoing gesture
     * when a new gesture is dispatched, so only one active hold gesture is reliable at a time.
     */
    fun startHoldGesture(
        x: Float,
        y: Float,
        actionLabel: String = "hold",
        onResult: ((Boolean, String) -> Unit)? = null
    ) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            performTap(x, y, 120L, actionLabel, onResult)
            return
        }
        val path = Path().apply { moveTo(x, y) }
        val stroke = GestureDescription.StrokeDescription(path, 0L, 50L, true)
        currentHoldX = x
        currentHoldY = y
        currentContinuationStroke = stroke
        dispatchSingleStroke(stroke, "$actionLabel:start", onResult, keepContinuation = true)
    }

    fun moveHoldGesture(
        toX: Float,
        toY: Float,
        durationMs: Long = 50L,
        actionLabel: String = "move"
    ) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val prev = currentContinuationStroke ?: return
        val path = Path().apply {
            moveTo(currentHoldX, currentHoldY)
            lineTo(toX, toY)
        }
        currentHoldX = toX
        currentHoldY = toY
        val nextStroke = prev.continueStroke(path, 0L, durationMs.coerceIn(20L, 500L), true)
        currentContinuationStroke = nextStroke
        dispatchSingleStroke(nextStroke, "$actionLabel:move", null, keepContinuation = true)
    }

    fun releaseHoldGesture(
        actionLabel: String = "hold",
        onResult: ((Boolean, String) -> Unit)? = null
    ) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            currentContinuationStroke = null
            onResult?.invoke(true, "completed")
            return
        }
        val prev = currentContinuationStroke ?: run {
            onResult?.invoke(false, "no_active_hold")
            return
        }
        currentContinuationStroke = null
        val path = Path().apply { moveTo(currentHoldX, currentHoldY) }
        val endStroke = prev.continueStroke(path, 0L, 30L, false)
        dispatchSingleStroke(endStroke, "$actionLabel:release", onResult, keepContinuation = false)
    }

    private fun dispatchSingleStroke(
        stroke: GestureDescription.StrokeDescription,
        actionLabel: String,
        onResult: ((Boolean, String) -> Unit)?,
        keepContinuation: Boolean = false
    ) {
        mainHandler.post {
            val builder = GestureDescription.Builder()
            builder.addStroke(stroke)
            val gesture = builder.build()
            gestureInProgress.set(true)

            val dispatched = dispatchGesture(
                gesture,
                object : GestureResultCallback() {
                    override fun onCompleted(gestureDescription: GestureDescription?) {
                        gestureInProgress.set(false)
                        if (!keepContinuation) {
                            currentContinuationStroke = null
                        }
                        TouchKeyMethodChannel.emitEvent(
                            mapOf(
                                "type" to "gesture_result",
                                "action" to actionLabel,
                                "status" to "completed"
                            )
                        )
                        onResult?.invoke(true, "completed")
                    }

                    override fun onCancelled(gestureDescription: GestureDescription?) {
                        gestureInProgress.set(false)
                        if (!keepContinuation) {
                            currentContinuationStroke = null
                        }
                        TouchKeyMethodChannel.emitEvent(
                            mapOf(
                                "type" to "gesture_result",
                                "action" to actionLabel,
                                "status" to "cancelled"
                            )
                        )
                        onResult?.invoke(false, "cancelled")
                    }
                },
                mainHandler
            )

            if (!dispatched) {
                gestureInProgress.set(false)
                currentContinuationStroke = null
                TouchKeyMethodChannel.emitEvent(
                    mapOf(
                        "type" to "gesture_result",
                        "action" to actionLabel,
                        "status" to "dispatch_failed"
                    )
                )
                onResult?.invoke(false, "dispatch_failed")
            }
        }
    }
}

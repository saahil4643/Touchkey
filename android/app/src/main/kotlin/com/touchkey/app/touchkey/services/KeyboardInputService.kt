package com.touchkey.app.touchkey.services

import android.content.Context
import android.os.Build
import android.util.DisplayMetrics
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.WindowManager
import com.touchkey.app.touchkey.MappingEntry
import com.touchkey.app.touchkey.TouchKeyStorage
import com.touchkey.app.touchkey.channels.TouchKeyMethodChannel
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.PrintWriter
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean

object KeyboardInputService {

    const val BRIDGE_PORT = 27185

    private val controllerActive = AtomicBoolean(false)
    private val pressedKeys = ConcurrentHashMap<String, MappingEntry>()
    private val bridgeRunning = AtomicBoolean(false)
    private val pcBridgeConnected = AtomicBoolean(false)

    @Volatile
    private var serverSocket: ServerSocket? = null

    @Volatile
    private var serverThread: Thread? = null

    @Volatile
    private var cachedMappings: List<MappingEntry> = emptyList()

    fun isControllerActive(): Boolean = controllerActive.get()

    fun isPcBridgeConnected(): Boolean = pcBridgeConnected.get()

    fun setControllerActive(context: Context, active: Boolean) {
        controllerActive.set(active)
        if (active) {
            reloadMappings(context)
            val settings = TouchKeyStorage.loadSettings(context)
            if (settings.inputSource == "scrcpy" || settings.inputSource == "both") {
                startPcBridgeServer(context.applicationContext)
            } else {
                stopPcBridgeServer()
            }
        } else {
            releaseAllPressedKeys()
            stopPcBridgeServer()
        }
        TouchKeyMethodChannel.emitEvent(
            mapOf(
                "type" to "controller_state",
                "active" to active,
                "pcBridgeConnected" to pcBridgeConnected.get()
            )
        )
    }

    fun reloadMappings(context: Context) {
        cachedMappings = TouchKeyStorage.loadActiveMappings(context)
    }

    fun releaseAllPressedKeys() {
        val entries = pressedKeys.values.toList()
        pressedKeys.clear()
        val acc = TouchKeyAccessibilityService.instance ?: return
        for (entry in entries) {
            if (entry.gestureType == "hold") {
                acc.releaseHoldGesture(entry.actionName)
            }
        }
    }

    fun handleAndroidKeyEvent(context: Context, event: KeyEvent): Boolean {
        val keyName = normalizeAndroidKeyCode(event.keyCode) ?: return false
        val shift = event.isShiftPressed
        val ctrl = event.isCtrlPressed
        val alt = event.isAltPressed

        return when (event.action) {
            KeyEvent.ACTION_DOWN -> {
                if (event.repeatCount > 0) {
                    // Prevent repeated triggering from key-repeat events.
                    return pressedKeys.containsKey(keyName)
                }
                handleKeyDown(context, keyName, shift, ctrl, alt, source = "physical")
            }
            KeyEvent.ACTION_UP -> {
                handleKeyUp(keyName, source = "physical")
            }
            else -> false
        }
    }

    fun handleAndroidMouseEvent(context: Context, event: MotionEvent): Boolean {
        if (!controllerActive.get()) return false
        val buttonName = when (event.actionButton) {
            MotionEvent.BUTTON_PRIMARY -> "MOUSE_LEFT"
            MotionEvent.BUTTON_SECONDARY -> "MOUSE_RIGHT"
            MotionEvent.BUTTON_TERTIARY -> "MOUSE_MIDDLE"
            else -> null
        } ?: return false

        return when (event.actionMasked) {
            MotionEvent.ACTION_BUTTON_PRESS -> handleKeyDown(context, buttonName, false, false, false, source = "mouse")
            MotionEvent.ACTION_BUTTON_RELEASE -> handleKeyUp(buttonName, source = "mouse")
            else -> false
        }
    }

    fun handleKeyDown(
        context: Context,
        rawKeyCode: String,
        shift: Boolean = false,
        ctrl: Boolean = false,
        alt: Boolean = false,
        source: String = "unknown"
    ): Boolean {
        val keyCode = rawKeyCode.uppercase()
        if (pressedKeys.containsKey(keyCode)) {
            // Already held down; ignore duplicate down/repeat.
            return true
        }

        if (cachedMappings.isEmpty()) {
            reloadMappings(context)
        }

        val mapping = cachedMappings.firstOrNull { m ->
            m.enabled &&
                m.keyCode.equals(keyCode, ignoreCase = true) &&
                (!m.requireShift || shift) &&
                (!m.requireCtrl || ctrl) &&
                (!m.requireAlt || alt)
        }

        TouchKeyMethodChannel.emitEvent(
            mapOf(
                "type" to "input_event",
                "keyCode" to keyCode,
                "action" to "down",
                "source" to source,
                "mapped" to (mapping != null),
                "actionName" to (mapping?.actionName ?: "")
            )
        )

        if (mapping == null) {
            return false
        }

        pressedKeys[keyCode] = mapping
        dispatchMappingDown(context, mapping)
        return true
    }

    fun handleKeyUp(rawKeyCode: String, source: String = "unknown"): Boolean {
        val keyCode = rawKeyCode.uppercase()
        val mapping = pressedKeys.remove(keyCode)

        TouchKeyMethodChannel.emitEvent(
            mapOf(
                "type" to "input_event",
                "keyCode" to keyCode,
                "action" to "up",
                "source" to source,
                "mapped" to (mapping != null),
                "actionName" to (mapping?.actionName ?: "")
            )
        )

        if (mapping == null) {
            return false
        }

        if (mapping.gestureType == "hold") {
            TouchKeyAccessibilityService.instance?.releaseHoldGesture(mapping.actionName)
        }
        return true
    }

    private fun dispatchMappingDown(context: Context, mapping: MappingEntry) {
        val acc = TouchKeyAccessibilityService.instance
        if (acc == null) {
            TouchKeyMethodChannel.emitEvent(
                mapOf(
                    "type" to "error",
                    "message" to "AccessibilityService is not enabled; cannot inject touch for ${mapping.actionName}."
                )
            )
            return
        }

        val (width, height) = getScreenSizePx(context)
        val px = (mapping.x * width).coerceIn(0f, (width - 1).toFloat())
        val py = (mapping.y * height).coerceIn(0f, (height - 1).toFloat())

        when (mapping.gestureType) {
            "tap" -> acc.performTap(px, py, mapping.durationMs, mapping.actionName)
            "longPress" -> acc.performLongPress(px, py, mapping.durationMs.coerceAtLeast(450L), mapping.actionName)
            "swipe" -> {
                val ex = (mapping.endX * width).coerceIn(0f, (width - 1).toFloat())
                val ey = (mapping.endY * height).coerceIn(0f, (height - 1).toFloat())
                acc.performSwipe(px, py, ex, ey, mapping.durationMs.coerceAtLeast(120L), mapping.actionName)
            }
            "hold" -> acc.startHoldGesture(px, py, mapping.actionName)
            else -> acc.performTap(px, py, mapping.durationMs, mapping.actionName)
        }
    }

    fun getScreenSizePx(context: Context): Pair<Int, Int> {
        val wm = context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val bounds = wm.currentWindowMetrics.bounds
            Pair(bounds.width().coerceAtLeast(1), bounds.height().coerceAtLeast(1))
        } else {
            @Suppress("DEPRECATION")
            val metrics = DisplayMetrics()
            @Suppress("DEPRECATION")
            wm.defaultDisplay.getRealMetrics(metrics)
            Pair(metrics.widthPixels.coerceAtLeast(1), metrics.heightPixels.coerceAtLeast(1))
        }
    }

    private fun startPcBridgeServer(context: Context) {
        if (bridgeRunning.getAndSet(true)) return

        serverThread = Thread {
            try {
                val loopback = InetAddress.getByName("127.0.0.1")
                val ss = ServerSocket(BRIDGE_PORT, 4, loopback)
                serverSocket = ss

                while (bridgeRunning.get() && !ss.isClosed) {
                    val client: Socket = try {
                        ss.accept()
                    } catch (_: Exception) {
                        break
                    }
                    handleBridgeClient(context, client)
                }
            } catch (e: Exception) {
                TouchKeyMethodChannel.emitEvent(
                    mapOf(
                        "type" to "error",
                        "message" to "PC Bridge server error: ${e.message}"
                    )
                )
            } finally {
                bridgeRunning.set(false)
                pcBridgeConnected.set(false)
            }
        }.apply {
            name = "TouchKey-PCBridge"
            isDaemon = true
            start()
        }
    }

    private fun handleBridgeClient(context: Context, client: Socket) {
        pcBridgeConnected.set(true)
        TouchKeyMethodChannel.emitEvent(
            mapOf(
                "type" to "pc_bridge_state",
                "connected" to true
            )
        )
        try {
            val reader = BufferedReader(InputStreamReader(client.getInputStream()))
            val writer = PrintWriter(client.getOutputStream(), true)
            writer.println("{\"type\":\"hello\",\"app\":\"TouchKey\",\"port\":$BRIDGE_PORT}")

            var line: String? = reader.readLine()
            while (line != null && bridgeRunning.get()) {
                processBridgeJsonLine(context, line, writer)
                line = reader.readLine()
            }
        } catch (_: Exception) {
            // Client disconnected.
        } finally {
            try {
                client.close()
            } catch (_: Exception) {
            }
            pcBridgeConnected.set(false)
            releaseAllPressedKeys()
            TouchKeyMethodChannel.emitEvent(
                mapOf(
                    "type" to "pc_bridge_state",
                    "connected" to false
                )
            )
        }
    }

    private fun processBridgeJsonLine(context: Context, line: String, writer: PrintWriter) {
        if (line.isBlank()) return
        try {
            val obj = JSONObject(line)
            when (obj.optString("type")) {
                "ping" -> {
                    writer.println("{\"type\":\"pong\",\"active\":${controllerActive.get()}}")
                }
                "key" -> {
                    val code = obj.optString("code", "").uppercase()
                    val action = obj.optString("action", "down")
                    val shift = obj.optBoolean("shift", false)
                    val ctrl = obj.optBoolean("ctrl", false)
                    val alt = obj.optBoolean("alt", false)
                    if (code.isNotEmpty() && controllerActive.get()) {
                        if (action == "down") {
                            handleKeyDown(context, code, shift, ctrl, alt, source = "scrcpy")
                        } else if (action == "up") {
                            handleKeyUp(code, source = "scrcpy")
                        }
                    }
                }
                "mouse" -> {
                    val button = obj.optString("button", "").uppercase()
                    val action = obj.optString("action", "down")
                    if (button.isNotEmpty() && controllerActive.get()) {
                        if (action == "down") {
                            handleKeyDown(context, button, source = "scrcpy")
                        } else if (action == "up") {
                            handleKeyUp(button, source = "scrcpy")
                        }
                    }
                }
            }
        } catch (_: Exception) {
            // Ignore malformed JSON line.
        }
    }

    private fun stopPcBridgeServer() {
        bridgeRunning.set(false)
        pcBridgeConnected.set(false)
        try {
            serverSocket?.close()
        } catch (_: Exception) {
        }
        serverSocket = null
        serverThread = null
    }

    fun normalizeAndroidKeyCode(keyCode: Int): String? {
        return when (keyCode) {
            KeyEvent.KEYCODE_W -> "W"
            KeyEvent.KEYCODE_A -> "A"
            KeyEvent.KEYCODE_S -> "S"
            KeyEvent.KEYCODE_D -> "D"
            KeyEvent.KEYCODE_E -> "E"
            KeyEvent.KEYCODE_Q -> "Q"
            KeyEvent.KEYCODE_R -> "R"
            KeyEvent.KEYCODE_F -> "F"
            KeyEvent.KEYCODE_G -> "G"
            KeyEvent.KEYCODE_C -> "C"
            KeyEvent.KEYCODE_V -> "V"
            KeyEvent.KEYCODE_X -> "X"
            KeyEvent.KEYCODE_Z -> "Z"
            KeyEvent.KEYCODE_B -> "B"
            KeyEvent.KEYCODE_M -> "M"
            KeyEvent.KEYCODE_I -> "I"
            KeyEvent.KEYCODE_TAB -> "TAB"
            KeyEvent.KEYCODE_SPACE -> "SPACE"
            KeyEvent.KEYCODE_SHIFT_LEFT, KeyEvent.KEYCODE_SHIFT_RIGHT -> "SHIFT"
            KeyEvent.KEYCODE_CTRL_LEFT, KeyEvent.KEYCODE_CTRL_RIGHT -> "CTRL"
            KeyEvent.KEYCODE_ALT_LEFT, KeyEvent.KEYCODE_ALT_RIGHT -> "ALT"
            KeyEvent.KEYCODE_ENTER -> "ENTER"
            KeyEvent.KEYCODE_ESCAPE -> "ESC"
            KeyEvent.KEYCODE_0 -> "0"
            KeyEvent.KEYCODE_1 -> "1"
            KeyEvent.KEYCODE_2 -> "2"
            KeyEvent.KEYCODE_3 -> "3"
            KeyEvent.KEYCODE_4 -> "4"
            KeyEvent.KEYCODE_5 -> "5"
            KeyEvent.KEYCODE_6 -> "6"
            KeyEvent.KEYCODE_7 -> "7"
            KeyEvent.KEYCODE_8 -> "8"
            KeyEvent.KEYCODE_9 -> "9"
            KeyEvent.KEYCODE_DPAD_UP -> "UP"
            KeyEvent.KEYCODE_DPAD_DOWN -> "DOWN"
            KeyEvent.KEYCODE_DPAD_LEFT -> "LEFT"
            KeyEvent.KEYCODE_DPAD_RIGHT -> "RIGHT"
            else -> {
                val label = KeyEvent.keyCodeToString(keyCode)
                if (label.startsWith("KEYCODE_")) label.removePrefix("KEYCODE_") else null
            }
        }
    }
}

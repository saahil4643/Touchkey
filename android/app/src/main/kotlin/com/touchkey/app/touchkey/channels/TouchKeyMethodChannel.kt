package com.touchkey.app.touchkey.channels

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.text.TextUtils
import com.touchkey.app.touchkey.TouchKeyStorage
import com.touchkey.app.touchkey.UpdateManager
import com.touchkey.app.touchkey.services.FloatingOverlayService
import com.touchkey.app.touchkey.services.KeyboardInputService
import com.touchkey.app.touchkey.services.TouchKeyAccessibilityService
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class TouchKeyMethodChannel(
    private val context: Context,
    messenger: BinaryMessenger
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    companion object {
        const val METHOD_CHANNEL = "com.touchkey.app/control"
        const val EVENT_CHANNEL = "com.touchkey.app/events"

        private val mainHandler = Handler(Looper.getMainLooper())

        @Volatile
        private var eventSink: EventChannel.EventSink? = null

        fun emitEvent(data: Map<String, Any?>) {
            mainHandler.post {
                eventSink?.success(data)
            }
        }
    }

    private val methodChannel = MethodChannel(messenger, METHOD_CHANNEL)
    private val eventChannel = EventChannel(messenger, EVENT_CHANNEL)

    init {
        methodChannel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(this)
    }

    fun dispose() {
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
        eventSink = null
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getStatus" -> {
                val (w, h) = KeyboardInputService.getScreenSizePx(context)
                result.success(
                    mapOf(
                        "accessibilityEnabled" to isAccessibilityServiceEnabled(),
                        "accessibilityRunning" to TouchKeyAccessibilityService.isRunning(),
                        "overlayPermission" to Settings.canDrawOverlays(context),
                        "overlayRunning" to FloatingOverlayService.isRunning,
                        "controllerActive" to KeyboardInputService.isControllerActive(),
                        "pcBridgeConnected" to KeyboardInputService.isPcBridgeConnected(),
                        "pcBridgePort" to KeyboardInputService.BRIDGE_PORT,
                        "androidSdk" to Build.VERSION.SDK_INT,
                        "androidRelease" to Build.VERSION.RELEASE,
                        "screenWidth" to w,
                        "screenHeight" to h
                    )
                )
            }

            "openAccessibilitySettings" -> {
                val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK
                }
                context.startActivity(intent)
                result.success(true)
            }

            "requestOverlayPermission" -> {
                if (Settings.canDrawOverlays(context)) {
                    result.success(true)
                    return
                }
                val intent = Intent(
                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                    Uri.parse("package:${context.packageName}")
                ).apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK
                }
                context.startActivity(intent)
                result.success(false)
            }

            "startController" -> {
                if (!Settings.canDrawOverlays(context)) {
                    result.error("NO_OVERLAY_PERMISSION", "Overlay permission is required.", null)
                    return
                }
                val intent = Intent(context, FloatingOverlayService::class.java).apply {
                    action = FloatingOverlayService.ACTION_START
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
                result.success(true)
            }

            "stopController" -> {
                val intent = Intent(context, FloatingOverlayService::class.java).apply {
                    action = FloatingOverlayService.ACTION_STOP
                }
                context.startService(intent)
                KeyboardInputService.setControllerActive(context, false)
                result.success(true)
            }

            "refreshOverlay" -> {
                KeyboardInputService.reloadMappings(context)
                if (FloatingOverlayService.isRunning) {
                    val intent = Intent(context, FloatingOverlayService::class.java).apply {
                        action = FloatingOverlayService.ACTION_REFRESH
                    }
                    context.startService(intent)
                }
                result.success(true)
            }

            "saveProfiles" -> {
                val json = call.argument<String>("json") ?: "[]"
                TouchKeyStorage.saveProfilesJson(context, json)
                KeyboardInputService.reloadMappings(context)
                if (FloatingOverlayService.isRunning) {
                    val intent = Intent(context, FloatingOverlayService::class.java).apply {
                        action = FloatingOverlayService.ACTION_REFRESH
                    }
                    context.startService(intent)
                }
                result.success(true)
            }

            "loadProfiles" -> {
                result.success(TouchKeyStorage.loadProfilesJson(context))
            }

            "saveActiveProfileId" -> {
                val id = call.argument<String>("profileId") ?: ""
                TouchKeyStorage.saveActiveProfileId(context, id)
                KeyboardInputService.reloadMappings(context)
                if (FloatingOverlayService.isRunning) {
                    val intent = Intent(context, FloatingOverlayService::class.java).apply {
                        action = FloatingOverlayService.ACTION_REFRESH
                    }
                    context.startService(intent)
                }
                result.success(true)
            }

            "loadActiveProfileId" -> {
                result.success(TouchKeyStorage.loadActiveProfileId(context))
            }

            "saveSettings" -> {
                val json = call.argument<String>("json") ?: "{}"
                TouchKeyStorage.saveSettingsJson(context, json)
                if (FloatingOverlayService.isRunning) {
                    val intent = Intent(context, FloatingOverlayService::class.java).apply {
                        action = FloatingOverlayService.ACTION_REFRESH
                    }
                    context.startService(intent)
                }
                result.success(true)
            }

            "loadSettings" -> {
                result.success(TouchKeyStorage.loadSettingsJson(context))
            }

            "simulateKey" -> {
                val keyCode = call.argument<String>("keyCode") ?: ""
                val action = call.argument<String>("action") ?: "tap"
                if (keyCode.isEmpty()) {
                    result.error("INVALID_KEY", "keyCode is required", null)
                    return
                }
                if (action == "up") {
                    KeyboardInputService.handleKeyUp(keyCode, source = "test")
                } else {
                    KeyboardInputService.handleKeyDown(context, keyCode, source = "test")
                    if (action == "tap") {
                        KeyboardInputService.handleKeyUp(keyCode, source = "test")
                    }
                }
                result.success(true)
            }

            "testGesture" -> {
                val acc = TouchKeyAccessibilityService.instance
                if (acc == null) {
                    result.error("NO_ACCESSIBILITY", "AccessibilityService is not running.", null)
                    return
                }
                val xNorm = (call.argument<Double>("x") ?: 0.5).toFloat().coerceIn(0f, 1f)
                val yNorm = (call.argument<Double>("y") ?: 0.5).toFloat().coerceIn(0f, 1f)
                val gestureType = call.argument<String>("gestureType") ?: "tap"
                val (w, h) = KeyboardInputService.getScreenSizePx(context)
                val px = xNorm * w
                val py = yNorm * h

                when (gestureType) {
                    "longPress" -> acc.performLongPress(px, py, 500L, "testGesture") { ok, status ->
                        mainHandler.post { result.success(mapOf("ok" to ok, "status" to status)) }
                    }
                    "swipe" -> {
                        val endXNorm = (call.argument<Double>("endX") ?: 0.5).toFloat().coerceIn(0f, 1f)
                        val endYNorm = (call.argument<Double>("endY") ?: 0.3).toFloat().coerceIn(0f, 1f)
                        acc.performSwipe(px, py, endXNorm * w, endYNorm * h, 220L, "testGesture") { ok, status ->
                            mainHandler.post { result.success(mapOf("ok" to ok, "status" to status)) }
                        }
                    }
                    else -> acc.performTap(px, py, 60L, "testGesture") { ok, status ->
                        mainHandler.post { result.success(mapOf("ok" to ok, "status" to status)) }
                    }
                }
            }

            "getAppVersion" -> {
                val (versionName, versionCode) = UpdateManager.getAppVersion(context)
                result.success(
                    mapOf(
                        "versionName" to versionName,
                        "versionCode" to versionCode
                    )
                )
            }

            "checkForUpdate" -> {
                Thread {
                    try {
                        val info = UpdateManager.checkForUpdate(context)
                        mainHandler.post { result.success(info) }
                    } catch (e: Exception) {
                        mainHandler.post {
                            result.error("UPDATE_CHECK_FAILED", e.message, null)
                        }
                    }
                }.start()
            }

            "downloadAndInstallUpdate" -> {
                val url = call.argument<String>("downloadUrl") ?: ""
                if (url.isBlank()) {
                    result.error("INVALID_URL", "downloadUrl is required", null)
                    return
                }
                Thread {
                    try {
                        val res = UpdateManager.downloadAndInstall(context, url)
                        mainHandler.post { result.success(res) }
                    } catch (e: Exception) {
                        mainHandler.post {
                            result.error("UPDATE_DOWNLOAD_FAILED", e.message, null)
                        }
                    }
                }.start()
            }

            "installDownloadedUpdate" -> {
                try {
                    result.success(UpdateManager.installDownloadedUpdate(context))
                } catch (e: Exception) {
                    result.error("UPDATE_INSTALL_FAILED", e.message, null)
                }
            }

            else -> result.notImplemented()
        }
    }

    private fun isAccessibilityServiceEnabled(): Boolean {
        val expectedComponent = ComponentName(context, TouchKeyAccessibilityService::class.java)
        val enabledServices = Settings.Secure.getString(
            context.contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
        ) ?: return false

        val splitter = TextUtils.SimpleStringSplitter(':')
        splitter.setString(enabledServices)
        while (splitter.hasNext()) {
            val componentString = splitter.next()
            val enabledComponent = ComponentName.unflattenFromString(componentString)
            if (enabledComponent != null && enabledComponent == expectedComponent) {
                return true
            }
        }
        return false
    }
}

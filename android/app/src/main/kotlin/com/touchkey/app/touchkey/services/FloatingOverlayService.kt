package com.touchkey.app.touchkey.services

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.util.TypedValue
import android.view.Gravity
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import androidx.core.app.NotificationCompat
import com.touchkey.app.touchkey.MainActivity
import com.touchkey.app.touchkey.MappingEntry
import com.touchkey.app.touchkey.TouchKeyStorage
import com.touchkey.app.touchkey.channels.TouchKeyMethodChannel
import kotlin.math.abs

class FloatingOverlayService : Service() {

    companion object {
        const val ACTION_START = "com.touchkey.app.touchkey.START_OVERLAY"
        const val ACTION_STOP = "com.touchkey.app.touchkey.STOP_OVERLAY"
        const val ACTION_REFRESH = "com.touchkey.app.touchkey.REFRESH_OVERLAY"

        private const val CHANNEL_ID = "touchkey_controller_channel"
        private const val NOTIFICATION_ID = 4101

        @Volatile
        var isRunning: Boolean = false
            private set
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var windowManager: WindowManager? = null
    private var controlHubView: LinearLayout? = null
    private var controlHubParams: WindowManager.LayoutParams? = null
    private val markerViews = mutableListOf<View>()
    private var keyPickerOverlay: View? = null

    private var statusDotView: View? = null
    private var toggleButtonView: TextView? = null
    private var editButtonView: TextView? = null
    private var addButtonView: TextView? = null

    private var markersVisible: Boolean = true
    private var isEditMode: Boolean = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                KeyboardInputService.setControllerActive(applicationContext, false)
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_REFRESH -> {
                if (isRunning) {
                    refreshMarkers()
                    updateHubVisuals()
                }
                return START_STICKY
            }
        }

        if (!Settings.canDrawOverlays(this)) {
            TouchKeyMethodChannel.emitEvent(
                mapOf(
                    "type" to "error",
                    "message" to "Overlay permission (SYSTEM_ALERT_WINDOW) is not granted."
                )
            )
            stopSelf()
            return START_NOT_STICKY
        }

        startForegroundWithNotification()

        if (!isRunning) {
            isRunning = true
            val settings = TouchKeyStorage.loadSettings(applicationContext)
            markersVisible = settings.showTargetMarkers
            showControlHub()
            refreshMarkers()
            KeyboardInputService.setControllerActive(applicationContext, true)
            TouchKeyMethodChannel.emitEvent(
                mapOf(
                    "type" to "overlay_state",
                    "running" to true
                )
            )
        } else {
            refreshMarkers()
            updateHubVisuals()
        }

        return START_STICKY
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        if (isRunning) {
            // Delay slightly so DisplayMetrics reflects the post-rotation dimensions on Android 9.
            mainHandler.postDelayed({
                if (isRunning) refreshMarkers()
            }, 150L)
        }
    }

    override fun onDestroy() {
        super.onDestroy()
        isRunning = false
        isEditMode = false
        KeyboardInputService.setControllerActive(applicationContext, false)
        dismissKeyPicker()
        removeControlHub()
        clearMarkers()
        TouchKeyMethodChannel.emitEvent(
            mapOf(
                "type" to "overlay_state",
                "running" to false
            )
        )
    }

    private fun startForegroundWithNotification() {
        val openAppIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val pendingFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val openPending = PendingIntent.getActivity(this, 0, openAppIntent, pendingFlags)

        val stopIntent = Intent(this, FloatingOverlayService::class.java).apply {
            action = ACTION_STOP
        }
        val stopPending = PendingIntent.getService(this, 1, stopIntent, pendingFlags)

        val notification: Notification = NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("TouchKey Controller Active")
            .setContentText("Floating gaming overlay & keymapper running")
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setContentIntent(openPending)
            .setOngoing(true)
            .addAction(android.R.drawable.ic_menu_close_clear_cancel, "Stop", stopPending)
            .build()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "TouchKey Controller",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Keeps the TouchKey floating gaming overlay active"
            }
            val nm = getSystemService(NotificationManager::class.java)
            nm?.createNotificationChannel(channel)
        }
    }

    private fun overlayWindowType(): Int {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }
    }

    private fun dp(value: Float): Int {
        return TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value,
            resources.displayMetrics
        ).toInt()
    }

    private fun showControlHub() {
        if (controlHubView != null) return

        val container = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(10f), dp(6f), dp(10f), dp(6f))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#D9141923"))
                cornerRadius = dp(20f).toFloat()
                setStroke(dp(1.5f), Color.parseColor("#FF00E5FF"))
            }
        }

        val dot = View(this).apply {
            val size = dp(10f)
            layoutParams = LinearLayout.LayoutParams(size, size).apply {
                marginEnd = dp(6f)
            }
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#FF00E676"))
            }
        }
        statusDotView = dot

        val title = TextView(this).apply {
            text = "TK"
            setTextColor(Color.WHITE)
            textSize = 12f
            setPadding(0, 0, dp(6f), 0)
        }

        val toggleBtn = TextView(this).apply {
            text = "ON"
            setTextColor(Color.parseColor("#FF00E676"))
            textSize = 11f
            setPadding(dp(7f), dp(3f), dp(7f), dp(3f))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#3300E676"))
                cornerRadius = dp(10f).toFloat()
            }
            setOnClickListener {
                val next = !KeyboardInputService.isControllerActive()
                KeyboardInputService.setControllerActive(applicationContext, next)
                updateHubVisuals()
            }
        }
        toggleButtonView = toggleBtn

        val hudBtn = TextView(this).apply {
            text = "HUD"
            setTextColor(Color.parseColor("#FF00E5FF"))
            textSize = 11f
            setPadding(dp(7f), dp(3f), dp(7f), dp(3f))
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                marginStart = dp(5f)
            }
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#3300E5FF"))
                cornerRadius = dp(10f).toFloat()
            }
            setOnClickListener {
                markersVisible = !markersVisible
                refreshMarkers()
            }
        }

        val editBtn = TextView(this).apply {
            text = "MAP"
            setTextColor(Color.parseColor("#FF00E676"))
            textSize = 11f
            setPadding(dp(7f), dp(3f), dp(7f), dp(3f))
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                marginStart = dp(5f)
            }
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#3300E676"))
                cornerRadius = dp(10f).toFloat()
            }
            setOnClickListener {
                isEditMode = !isEditMode
                if (isEditMode) {
                    markersVisible = true
                } else {
                    dismissKeyPicker()
                    KeyboardInputService.reloadMappings(applicationContext)
                    TouchKeyMethodChannel.emitEvent(mapOf("type" to "mappings_updated"))
                }
                updateHubVisuals()
                refreshMarkers()
            }
        }
        editButtonView = editBtn

        val addBtn = TextView(this).apply {
            text = "+ BTN"
            setTextColor(Color.parseColor("#FF090D14"))
            textSize = 11f
            visibility = View.GONE
            setPadding(dp(8f), dp(3f), dp(8f), dp(3f))
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                marginStart = dp(5f)
            }
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#FF00E676"))
                cornerRadius = dp(10f).toFloat()
            }
            setOnClickListener {
                spawnNewEmptyButton()
            }
        }
        addButtonView = addBtn

        val closeBtn = TextView(this).apply {
            text = "✕"
            setTextColor(Color.parseColor("#FFFF5252"))
            textSize = 12f
            setPadding(dp(8f), dp(2f), dp(4f), dp(2f))
            setOnClickListener {
                stopSelf()
            }
        }

        container.addView(dot)
        container.addView(title)
        container.addView(toggleBtn)
        container.addView(hudBtn)
        container.addView(editBtn)
        container.addView(addBtn)
        container.addView(closeBtn)

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            overlayWindowType(),
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = dp(16f)
            y = dp(48f)
        }

        attachHubDragListener(container, params)

        controlHubView = container
        controlHubParams = params
        windowManager?.addView(container, params)
    }

    private fun spawnNewEmptyButton() {
        val newMapping = MappingEntry(
            id = "map_${System.currentTimeMillis()}",
            actionName = "Unmapped Button",
            keyCode = "",
            gestureType = "tap",
            x = 0.5f,
            y = 0.5f,
            endX = 0.5f,
            endY = 0.5f,
            size = TouchKeyStorage.loadSettings(applicationContext).buttonSize,
            durationMs = 80L,
            enabled = true
        )
        TouchKeyStorage.upsertMappingInActiveProfile(applicationContext, newMapping)
        KeyboardInputService.reloadMappings(applicationContext)
        TouchKeyMethodChannel.emitEvent(mapOf("type" to "mappings_updated"))
        refreshMarkers()
    }

    private fun attachHubDragListener(view: View, params: WindowManager.LayoutParams) {
        var initialX = 0
        var initialY = 0
        var initialTouchX = 0f
        var initialTouchY = 0f

        view.setOnTouchListener { _, event ->
            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    initialX = params.x
                    initialY = params.y
                    initialTouchX = event.rawX
                    initialTouchY = event.rawY
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    params.x = initialX + (event.rawX - initialTouchX).toInt()
                    params.y = initialY + (event.rawY - initialTouchY).toInt()
                    windowManager?.updateViewLayout(view, params)
                    true
                }
                else -> false
            }
        }
    }

    private fun updateHubVisuals() {
        val active = KeyboardInputService.isControllerActive()
        (statusDotView?.background as? GradientDrawable)?.setColor(
            if (active) Color.parseColor("#FF00E676") else Color.parseColor("#FFFFAB40")
        )
        toggleButtonView?.apply {
            text = if (active) "ON" else "PAUSED"
            setTextColor(
                if (active) Color.parseColor("#FF00E676") else Color.parseColor("#FFFFAB40")
            )
        }

        (controlHubView?.background as? GradientDrawable)?.setStroke(
            dp(1.5f),
            if (isEditMode) Color.parseColor("#FF00E676") else Color.parseColor("#FF00E5FF")
        )
        editButtonView?.apply {
            text = if (isEditMode) "DONE" else "MAP"
            setTextColor(
                if (isEditMode) Color.parseColor("#FF090D14") else Color.parseColor("#FF00E676")
            )
            (background as? GradientDrawable)?.setColor(
                if (isEditMode) Color.parseColor("#FF00E676") else Color.parseColor("#3300E676")
            )
        }
        addButtonView?.visibility = if (isEditMode) View.VISIBLE else View.GONE
    }

    private fun refreshMarkers() {
        clearMarkers()
        val settings = TouchKeyStorage.loadSettings(applicationContext)
        if (!markersVisible || (!settings.showTargetMarkers && !isEditMode)) return

        val mappings = TouchKeyStorage.loadActiveMappings(applicationContext).filter { it.enabled }
        val (screenW, screenH) = KeyboardInputService.getScreenSizePx(applicationContext)
        val alpha = if (isEditMode) {
            235
        } else {
            (settings.overlayOpacity.coerceIn(0.15f, 1.0f) * 255).toInt()
        }

        val touchSlop = ViewConfiguration.get(this).scaledTouchSlop

        for (mapping in mappings) {
            val isUnmapped = mapping.keyCode.isBlank()
            val sizePx = dp(mapping.size.coerceIn(28f, 96f) * (settings.buttonSize / 48f))

            val borderColor = when {
                isUnmapped -> Color.argb(alpha, 255, 171, 64) // Amber for empty/unmapped button
                isEditMode -> Color.argb(alpha, 0, 230, 118) // Green in edit mode
                else -> Color.argb(alpha, 0, 229, 255)       // Cyan in normal HUD mode
            }
            val fillColor = when {
                isUnmapped -> Color.argb((alpha * 0.45f).toInt(), 255, 171, 64)
                isEditMode -> Color.argb((alpha * 0.40f).toInt(), 0, 230, 118)
                else -> Color.argb((alpha * 0.30f).toInt(), 0, 229, 255)
            }

            val marker = TextView(this).apply {
                text = if (isUnmapped) "?" else mapping.keyCode.replace("MOUSE_", "M_")
                gravity = Gravity.CENTER
                textSize = if (isUnmapped) 15f else 10f
                setTextColor(Color.argb(alpha, 255, 255, 255))
                background = GradientDrawable().apply {
                    shape = GradientDrawable.OVAL
                    setColor(fillColor)
                    setStroke(dp(if (isEditMode || isUnmapped) 2f else 1.5f), borderColor)
                }
            }

            val flags = if (isEditMode) {
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                    WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS
            } else {
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                    WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                    WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS
            }

            val params = WindowManager.LayoutParams(
                sizePx,
                sizePx,
                overlayWindowType(),
                flags,
                PixelFormat.TRANSLUCENT
            ).apply {
                gravity = Gravity.TOP or Gravity.START
                x = (mapping.x * screenW - sizePx / 2f).toInt().coerceIn(0, (screenW - sizePx).coerceAtLeast(0))
                y = (mapping.y * screenH - sizePx / 2f).toInt().coerceIn(0, (screenH - sizePx).coerceAtLeast(0))
            }

            if (isEditMode) {
                var startX = 0
                var startY = 0
                var downRawX = 0f
                var downRawY = 0f
                var dragged = false

                marker.setOnTouchListener { v, event ->
                    when (event.action) {
                        MotionEvent.ACTION_DOWN -> {
                            startX = params.x
                            startY = params.y
                            downRawX = event.rawX
                            downRawY = event.rawY
                            dragged = false
                            true
                        }
                        MotionEvent.ACTION_MOVE -> {
                            val dx = event.rawX - downRawX
                            val dy = event.rawY - downRawY
                            if (abs(dx) > touchSlop || abs(dy) > touchSlop) {
                                dragged = true
                            }
                            if (dragged) {
                                params.x = (startX + dx.toInt()).coerceIn(0, (screenW - sizePx).coerceAtLeast(0))
                                params.y = (startY + dy.toInt()).coerceIn(0, (screenH - sizePx).coerceAtLeast(0))
                                windowManager?.updateViewLayout(v, params)
                            }
                            true
                        }
                        MotionEvent.ACTION_UP -> {
                            if (dragged) {
                                val nx = ((params.x + sizePx / 2f) / screenW.toFloat()).coerceIn(0f, 1f)
                                val ny = ((params.y + sizePx / 2f) / screenH.toFloat()).coerceIn(0f, 1f)
                                val deltaX = nx - mapping.x
                                val deltaY = ny - mapping.y
                                val updated = mapping.copy(
                                    x = nx,
                                    y = ny,
                                    endX = (mapping.endX + deltaX).coerceIn(0f, 1f),
                                    endY = (mapping.endY + deltaY).coerceIn(0f, 1f)
                                )
                                TouchKeyStorage.upsertMappingInActiveProfile(applicationContext, updated)
                                KeyboardInputService.reloadMappings(applicationContext)
                                TouchKeyMethodChannel.emitEvent(mapOf("type" to "mappings_updated"))
                            } else {
                                // Clicked on the button -> open in-overlay key assignment popup!
                                showKeyPickerPopup(mapping)
                            }
                            true
                        }
                        else -> false
                    }
                }
            }

            try {
                windowManager?.addView(marker, params)
                markerViews.add(marker)
            } catch (_: Exception) {
            }
        }
    }

    private fun showKeyPickerPopup(mapping: MappingEntry) {
        dismissKeyPicker()

        var selectedKey = mapping.keyCode
        var selectedGesture = mapping.gestureType

        val root = FrameLayout(this).apply {
            setBackgroundColor(Color.parseColor("#99000000"))
            isFocusableInTouchMode = true
            requestFocus()
        }

        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(16f), dp(14f), dp(16f), dp(14f))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#FF141B26"))
                cornerRadius = dp(16f).toFloat()
                setStroke(dp(1.5f), Color.parseColor("#FF00E676"))
            }
        }

        val header = TextView(this).apply {
            text = if (selectedKey.isBlank()) "Map New Button" else "Edit Button (${mapping.actionName})"
            setTextColor(Color.WHITE)
            textSize = 15f
            setPadding(0, 0, 0, dp(8f))
        }

        val keyDisplay = TextView(this).apply {
            text = if (selectedKey.isBlank()) "Press a hardware key or tap below..." else "Assigned: $selectedKey"
            setTextColor(Color.parseColor("#FF00E5FF"))
            textSize = 13f
            gravity = Gravity.CENTER
            setPadding(dp(10f), dp(10f), dp(10f), dp(10f))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#FF0B0F17"))
                cornerRadius = dp(10f).toFloat()
                setStroke(dp(1f), Color.parseColor("#4400E5FF"))
            }
        }

        root.setOnKeyListener { _, keyCode, event ->
            if (event.action == KeyEvent.ACTION_DOWN) {
                val normalized = KeyboardInputService.normalizeAndroidKeyCode(keyCode)
                if (normalized != null) {
                    selectedKey = normalized
                    keyDisplay.text = "Assigned: $selectedKey"
                    return@setOnKeyListener true
                }
            }
            false
        }

        val quickKeys = listOf(
            "W", "A", "S", "D", "SPACE", "R",
            "F", "E", "Q", "C", "TAB", "SHIFT",
            "1", "2", "3", "MOUSE_LEFT", "MOUSE_RIGHT", "MOUSE_MIDDLE"
        )

        val keysContainer = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(0, dp(10f), 0, dp(8f))
        }

        for (rowKeys in quickKeys.chunked(6)) {
            val row = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                setPadding(0, dp(3f), 0, dp(3f))
            }
            for (k in rowKeys) {
                val chip = TextView(this).apply {
                    text = k.replace("MOUSE_", "M_")
                    setTextColor(Color.WHITE)
                    textSize = 10f
                    gravity = Gravity.CENTER
                    setPadding(dp(8f), dp(6f), dp(8f), dp(6f))
                    layoutParams = LinearLayout.LayoutParams(
                        0,
                        LinearLayout.LayoutParams.WRAP_CONTENT,
                        1f
                    ).apply {
                        marginEnd = dp(4f)
                    }
                    background = GradientDrawable().apply {
                        setColor(Color.parseColor("#FF1D2738"))
                        cornerRadius = dp(8f).toFloat()
                        setStroke(dp(1f), Color.parseColor("#44FFFFFF"))
                    }
                    setOnClickListener {
                        selectedKey = k
                        keyDisplay.text = "Assigned: $selectedKey"
                    }
                }
                row.addView(chip)
            }
            keysContainer.addView(row)
        }

        val gestureRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(0, dp(4f), 0, dp(10f))
        }
        val gestureButtons = mutableListOf<Pair<String, TextView>>()
        for (g in listOf("tap", "hold", "longPress", "swipe")) {
            val gBtn = TextView(this).apply {
                text = g.uppercase()
                textSize = 10f
                gravity = Gravity.CENTER
                setPadding(dp(8f), dp(6f), dp(8f), dp(6f))
                layoutParams = LinearLayout.LayoutParams(
                    0,
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                    1f
                ).apply {
                    marginEnd = dp(4f)
                }
                background = GradientDrawable().apply {
                    cornerRadius = dp(8f).toFloat()
                }
                setOnClickListener {
                    selectedGesture = g
                    for ((type, btn) in gestureButtons) {
                        val active = type == selectedGesture
                        btn.setTextColor(if (active) Color.parseColor("#FF090D14") else Color.WHITE)
                        (btn.background as? GradientDrawable)?.setColor(
                            if (active) Color.parseColor("#FF00E5FF") else Color.parseColor("#FF1D2738")
                        )
                    }
                }
            }
            val active = g == selectedGesture
            gBtn.setTextColor(if (active) Color.parseColor("#FF090D14") else Color.WHITE)
            (gBtn.background as? GradientDrawable)?.setColor(
                if (active) Color.parseColor("#FF00E5FF") else Color.parseColor("#FF1D2738")
            )
            gestureButtons.add(g to gBtn)
            gestureRow.addView(gBtn)
        }

        val actionRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.END
        }

        val deleteBtn = TextView(this).apply {
            text = "DELETE"
            setTextColor(Color.parseColor("#FFFF5252"))
            textSize = 12f
            setPadding(dp(12f), dp(8f), dp(12f), dp(8f))
            setOnClickListener {
                TouchKeyStorage.deleteMappingInActiveProfile(applicationContext, mapping.id)
                KeyboardInputService.reloadMappings(applicationContext)
                TouchKeyMethodChannel.emitEvent(mapOf("type" to "mappings_updated"))
                dismissKeyPicker()
                refreshMarkers()
            }
        }

        val cancelBtn = TextView(this).apply {
            text = "CANCEL"
            setTextColor(Color.LTGRAY)
            textSize = 12f
            setPadding(dp(12f), dp(8f), dp(12f), dp(8f))
            setOnClickListener {
                dismissKeyPicker()
            }
        }

        val saveBtn = TextView(this).apply {
            text = "SAVE"
            setTextColor(Color.parseColor("#FF090D14"))
            textSize = 12f
            setPadding(dp(16f), dp(8f), dp(16f), dp(8f))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#FF00E676"))
                cornerRadius = dp(10f).toFloat()
            }
            setOnClickListener {
                if (selectedKey.isBlank()) {
                    keyDisplay.text = "Please select or press a key first!"
                    return@setOnClickListener
                }
                val actionLabel = if (mapping.actionName == "Unmapped Button") {
                    "Key $selectedKey"
                } else {
                    mapping.actionName
                }
                val updated = mapping.copy(
                    keyCode = selectedKey,
                    actionName = actionLabel,
                    gestureType = selectedGesture
                )
                TouchKeyStorage.upsertMappingInActiveProfile(applicationContext, updated)
                KeyboardInputService.reloadMappings(applicationContext)
                TouchKeyMethodChannel.emitEvent(mapOf("type" to "mappings_updated"))
                dismissKeyPicker()
                refreshMarkers()
            }
        }

        actionRow.addView(deleteBtn)
        actionRow.addView(cancelBtn)
        actionRow.addView(saveBtn)

        card.addView(header)
        card.addView(keyDisplay)
        card.addView(keysContainer)
        card.addView(gestureRow)
        card.addView(actionRow)

        val scroll = ScrollView(this).apply {
            addView(card)
        }
        val cardLp = FrameLayout.LayoutParams(
            dp(330f),
            FrameLayout.LayoutParams.WRAP_CONTENT,
            Gravity.CENTER
        )
        root.addView(scroll, cardLp)

        val popupParams = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            overlayWindowType(),
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT
        )

        keyPickerOverlay = root
        windowManager?.addView(root, popupParams)
    }

    private fun dismissKeyPicker() {
        keyPickerOverlay?.let { v ->
            try {
                windowManager?.removeView(v)
            } catch (_: Exception) {
            }
        }
        keyPickerOverlay = null
    }

    private fun clearMarkers() {
        for (v in markerViews) {
            try {
                windowManager?.removeView(v)
            } catch (_: Exception) {
            }
        }
        markerViews.clear()
    }

    private fun removeControlHub() {
        controlHubView?.let { v ->
            try {
                windowManager?.removeView(v)
            } catch (_: Exception) {
            }
        }
        controlHubView = null
        controlHubParams = null
    }
}

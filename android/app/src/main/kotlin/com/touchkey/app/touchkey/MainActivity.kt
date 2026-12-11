package com.touchkey.app.touchkey

import android.view.KeyEvent
import android.view.MotionEvent
import com.touchkey.app.touchkey.channels.TouchKeyMethodChannel
import com.touchkey.app.touchkey.services.KeyboardInputService
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var touchKeyChannel: TouchKeyMethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        touchKeyChannel = TouchKeyMethodChannel(
            applicationContext,
            flutterEngine.dartExecutor.binaryMessenger
        )
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        touchKeyChannel?.dispose()
        touchKeyChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        if (event != null && KeyboardInputService.isControllerActive()) {
            if (KeyboardInputService.handleAndroidKeyEvent(applicationContext, event)) {
                return true
            }
        }
        return super.onKeyDown(keyCode, event)
    }

    override fun onKeyUp(keyCode: Int, event: KeyEvent?): Boolean {
        if (event != null && KeyboardInputService.isControllerActive()) {
            if (KeyboardInputService.handleAndroidKeyEvent(applicationContext, event)) {
                return true
            }
        }
        return super.onKeyUp(keyCode, event)
    }

    override fun onGenericMotionEvent(event: MotionEvent?): Boolean {
        if (event != null && KeyboardInputService.isControllerActive()) {
            if (KeyboardInputService.handleAndroidMouseEvent(applicationContext, event)) {
                return true
            }
        }
        return super.onGenericMotionEvent(event)
    }
}

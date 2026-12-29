package com.example.autoclickmobileapp.bridge

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import com.example.autoclickmobileapp.accessibility.AutoClickAccessibilityService
import com.example.autoclickmobileapp.accessibility.ClickPointSpec
import com.example.autoclickmobileapp.accessibility.ClickSessionConfig
import com.example.autoclickmobileapp.accessibility.ClickerRuntimeSnapshot
import com.example.autoclickmobileapp.overlay.FloatingOverlayController
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class NativeBridge(private val context: Context) {
    companion object {
        private const val TAG = "NativeBridge"
        private const val METHOD_CHANNEL_NAME = "autoclickmobileapp/native"
        private const val EVENT_CHANNEL_NAME = "autoclickmobileapp/events"
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null
    private var eventSink: EventChannel.EventSink? = null

    private val overlayController = FloatingOverlayController.getInstance(context)

    private val runtimeListener: (ClickerRuntimeSnapshot) -> Unit = { snapshot ->
        emitToFlutter(snapshot.toMap())
    }

    fun attach(engine: FlutterEngine) {
        val messenger = engine.dartExecutor.binaryMessenger
        overlayController.setEventCallback { eventMap ->
            emitToFlutter(eventMap)
        }

        methodChannel = MethodChannel(messenger, METHOD_CHANNEL_NAME).apply {
            setMethodCallHandler { call, result -> handleMethodCall(call, result) }
        }

        eventChannel = EventChannel(messenger, EVENT_CHANNEL_NAME).apply {
            setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                    AutoClickAccessibilityService.addStateListener(runtimeListener)
                    // Push current runtime/overlay state and flush any coordinates picked while detached.
                    emitToFlutter(AutoClickAccessibilityService.currentSnapshot().toMap())
                    emitToFlutter(overlayController.overlayStateMap())
                    for (pendingPoint in overlayController.drainPendingPickedPoints()) {
                        emitToFlutter(pendingPoint)
                    }
                }

                override fun onCancel(arguments: Any?) {
                    AutoClickAccessibilityService.removeStateListener(runtimeListener)
                    eventSink = null
                }
            })
        }

        Log.i(TAG, "MethodChannel and EventChannel attached")
    }

    fun detach() {
        AutoClickAccessibilityService.removeStateListener(runtimeListener)
        overlayController.setEventCallback(null)
        methodChannel?.setMethodCallHandler(null)
        eventChannel?.setStreamHandler(null)
        methodChannel = null
        eventChannel = null
        eventSink = null
    }

    private fun emitToFlutter(payload: Map<String, Any?>) {
        mainHandler.post {
            eventSink?.success(payload)
        }
    }

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "checkAccessibility" -> {
                // Report true only when the service is actually bound and ready to dispatch gestures.
                result.success(AutoClickAccessibilityService.isRunning())
            }
            "checkOverlayPermission" -> {
                result.success(overlayController.hasOverlayPermission())
            }
            "openAccessibilitySettings" -> {
                result.success(openSettingsIntent(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)))
            }
            "openOverlaySettings" -> {
                val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    Intent(
                        Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                        Uri.parse("package:${context.packageName}"),
                    )
                } else {
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                        data = Uri.parse("package:${context.packageName}")
                    }
                }
                result.success(openSettingsIntent(intent))
            }
            "startClicker" -> handleStartClicker(call, result)
            "pauseClicker" -> {
                val service = AutoClickAccessibilityService.getInstance()
                result.success(service?.pauseClicking() ?: false)
            }
            "resumeClicker" -> {
                val service = AutoClickAccessibilityService.getInstance()
                result.success(service?.resumeClicking() ?: false)
            }
            "stopClicker" -> {
                val service = AutoClickAccessibilityService.getInstance()
                result.success(service?.stopClicking() ?: true)
            }
            "getRuntimeState" -> {
                result.success(AutoClickAccessibilityService.currentSnapshot().toMap())
            }
            "showOverlay" -> handleShowOverlay(call, result)
            "hideOverlay" -> {
                result.success(overlayController.hideOverlay())
            }
            "isOverlayVisible" -> {
                result.success(overlayController.isOverlayVisible())
            }
            "isPickerActive" -> {
                result.success(overlayController.isPickerActive())
            }
            "syncOverlayConfig" -> {
                val config = parseSessionConfig(call.arguments)
                if (config == null) {
                    result.error(
                        "INVALID_ARGUMENTS",
                        "Invalid click configuration supplied to syncOverlayConfig.",
                        null,
                    )
                } else {
                    result.success(overlayController.syncConfig(config))
                }
            }
            "startPointPicker" -> handleStartPointPicker(result)
            "cancelPointPicker" -> {
                result.success(overlayController.cancelPointPicker())
            }
            else -> result.notImplemented()
        }
    }

    private fun handleStartPointPicker(result: MethodChannel.Result) {
        val currentStatus = AutoClickAccessibilityService.currentSnapshot().status
        if (currentStatus == "running" || currentStatus == "paused") {
            result.error(
                "SESSION_ACTIVE",
                "Stop the active click session before picking coordinates on screen.",
                null,
            )
            return
        }
        if (!overlayController.hasOverlayPermission()) {
            result.error(
                "OVERLAY_PERMISSION_DENIED",
                "Display over other apps permission is required to pick points on screen.",
                null,
            )
            return
        }
        result.success(overlayController.startPointPicker())
    }

    private fun handleShowOverlay(call: MethodCall, result: MethodChannel.Result) {
        if (!overlayController.hasOverlayPermission()) {
            result.error(
                "OVERLAY_PERMISSION_DENIED",
                "Display over other apps permission is disabled. Enable it in Android Settings first.",
                null,
            )
            return
        }

        val config = parseSessionConfig(call.arguments)
        if (config == null) {
            result.error(
                "INVALID_ARGUMENTS",
                "Invalid click configuration supplied to showOverlay.",
                null,
            )
            return
        }

        result.success(overlayController.showOverlay(config))
    }

    private fun handleStartClicker(call: MethodCall, result: MethodChannel.Result) {
        val service = AutoClickAccessibilityService.getInstance()
        if (service == null) {
            val detail = if (AutoClickAccessibilityService.isEnabledInSettings(context)) {
                "Auto Clicker is enabled in Android Settings, but the service is not connected. Toggle it off and on in Accessibility Settings."
            } else {
                "Auto Clicker Accessibility Service is not enabled. Enable it in Android Accessibility Settings first."
            }
            result.error("ACCESSIBILITY_NOT_ENABLED", detail, null)
            return
        }

        val config = parseSessionConfig(call.arguments)
        if (config == null) {
            result.error(
                "INVALID_ARGUMENTS",
                "Invalid click configuration payload supplied to startClicker.",
                null,
            )
            return
        }

        if (config.points.none { it.enabled }) {
            result.error(
                "NO_ENABLED_POINTS",
                "At least one enabled click point is required before starting.",
                null,
            )
            return
        }

        if (overlayController.isPickerActive()) {
            overlayController.cancelPointPicker()
        }
        overlayController.syncConfig(config)
        result.success(service.startClicking(config))
    }

    private fun parseSessionConfig(rawArgs: Any?): ClickSessionConfig? {
        val map = rawArgs as? Map<*, *> ?: return null

        val intervalMs = (map["intervalMs"] as? Number)?.toInt() ?: return null
        val pointDelayMs = (map["pointDelayMs"] as? Number)?.toInt() ?: return null
        val infiniteLoop = (map["infiniteLoop"] as? Boolean)
            ?: ((map["loopMode"] as? String) == "unlimited")
        val loopCount = (map["loopCount"] as? Number)?.toInt() ?: 1
        val useCustomDelay = (map["useCustomDelay"] as? Boolean) ?: false
        val rawPoints = map["points"] as? List<*> ?: return null

        if (intervalMs !in 1..AutoClickAccessibilityService.MAX_INTERVAL_MS) return null
        if (pointDelayMs !in 0..AutoClickAccessibilityService.MAX_DELAY_MS) return null
        if (!infiniteLoop && loopCount !in 1..AutoClickAccessibilityService.MAX_LOOP_COUNT) return null
        if (rawPoints.isEmpty() || rawPoints.size > AutoClickAccessibilityService.MAX_POINTS) return null

        val parsedPoints = ArrayList<ClickPointSpec>(rawPoints.size)
        for (item in rawPoints) {
            val pointMap = item as? Map<*, *> ?: return null
            val x = (pointMap["x"] as? Number)?.toInt() ?: return null
            val y = (pointMap["y"] as? Number)?.toInt() ?: return null
            val delayMs = (pointMap["delayMs"] as? Number)?.toInt() ?: 0
            val enabled = (pointMap["enabled"] as? Boolean) ?: true
            val id = (pointMap["id"] as? String)?.take(64) ?: ""
            val label = (pointMap["label"] as? String)?.take(64) ?: "Point"

            if (x < 0 || y < 0) return null
            if (delayMs !in 0..AutoClickAccessibilityService.MAX_DELAY_MS) return null

            parsedPoints.add(
                ClickPointSpec(
                    id = id,
                    label = label,
                    x = x,
                    y = y,
                    enabled = enabled,
                    delayMs = delayMs,
                ),
            )
        }

        return ClickSessionConfig(
            intervalMs = intervalMs,
            pointDelayMs = pointDelayMs,
            infiniteLoop = infiniteLoop,
            loopCount = loopCount,
            useCustomDelay = useCustomDelay,
            points = parsedPoints,
        )
    }

    private fun openSettingsIntent(intent: Intent): Boolean {
        return try {
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            context.startActivity(intent)
            true
        } catch (ex: Exception) {
            Log.e(TAG, "Unable to open Android Settings intent: ${ex.message}")
            false
        }
    }
}

package com.example.autoclickmobileapp.accessibility

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Path
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.text.TextUtils
import android.util.Log
import android.view.accessibility.AccessibilityEvent
import java.util.concurrent.CopyOnWriteArraySet

data class ClickPointSpec(
    val id: String,
    val label: String,
    val x: Int,
    val y: Int,
    val enabled: Boolean,
    val delayMs: Int,
)

data class ClickSessionConfig(
    val intervalMs: Int,
    val pointDelayMs: Int,
    val infiniteLoop: Boolean,
    val loopCount: Int,
    val useCustomDelay: Boolean,
    val points: List<ClickPointSpec>,
)

data class ClickerRuntimeSnapshot(
    val status: String,
    val clickCount: Int,
    val completedLoops: Int,
    val currentPointIndex: Int,
    val lastError: String? = null,
) {
    fun toMap(): Map<String, Any?> = mapOf(
        "eventType" to "runtimeState",
        "status" to status,
        "clickCount" to clickCount,
        "completedLoops" to completedLoops,
        "currentPointIndex" to currentPointIndex,
        "lastError" to lastError,
    )
}

class AutoClickAccessibilityService : AccessibilityService() {

    companion object {
        private const val TAG = "AutoClickAccessibility"
        private const val MIN_TAP_DURATION_MS = 10L
        private const val DEFAULT_TAP_DURATION_MS = 25L
        private const val MIN_SAFE_CADENCE_MS = 10L
        const val MAX_POINTS = 50
        const val MAX_INTERVAL_MS = 60_000
        const val MAX_DELAY_MS = 60_000
        const val MAX_LOOP_COUNT = 100_000

        @Volatile
        private var instance: AutoClickAccessibilityService? = null

        private val stateListeners = CopyOnWriteArraySet<(ClickerRuntimeSnapshot) -> Unit>()

        @Volatile
        private var lastSnapshot: ClickerRuntimeSnapshot = ClickerRuntimeSnapshot(
            status = "idle",
            clickCount = 0,
            completedLoops = 0,
            currentPointIndex = 0,
        )

        fun getInstance(): AutoClickAccessibilityService? = instance

        /** Returns true only when the AccessibilityService is actively bound and ready to dispatch gestures. */
        fun isRunning(): Boolean = instance != null

        /** Checks whether Android Settings lists the service as enabled (may still be disconnected after OS kill). */
        fun isEnabledInSettings(context: Context): Boolean {
            val expectedComponent = ComponentName(context, AutoClickAccessibilityService::class.java)
            val enabledServices = Settings.Secure.getString(
                context.contentResolver,
                Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
            ) ?: return false

            val splitter = TextUtils.SimpleStringSplitter(':')
            splitter.setString(enabledServices)
            while (splitter.hasNext()) {
                val componentName = ComponentName.unflattenFromString(splitter.next())
                if (componentName != null && componentName == expectedComponent) {
                    return true
                }
            }
            return false
        }

        fun addStateListener(listener: (ClickerRuntimeSnapshot) -> Unit) {
            stateListeners.add(listener)
        }

        fun removeStateListener(listener: (ClickerRuntimeSnapshot) -> Unit) {
            stateListeners.remove(listener)
        }

        fun currentSnapshot(): ClickerRuntimeSnapshot = instance?.snapshot() ?: lastSnapshot

        private fun publishSnapshot(snapshot: ClickerRuntimeSnapshot) {
            lastSnapshot = snapshot
            for (listener in stateListeners) {
                listener.invoke(snapshot)
            }
        }
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var activeConfig: ClickSessionConfig? = null
    private var enabledPoints: List<ClickPointSpec> = emptyList()
    private var status: String = "idle"
    private var clickCount: Int = 0
    private var completedLoops: Int = 0
    private var currentPointIndex: Int = 0
    private var lastError: String? = null
    private var pendingRunnable: Runnable? = null

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
        Log.i(TAG, "Accessibility service connected")
        emitState()
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        // Intentionally lightweight; canRetrieveWindowContent="false" ensures zero screen-content scraping.
    }

    override fun onInterrupt() {
        // onInterrupt does not unbind the service; pause active clicking safely without clearing instance.
        Log.w(TAG, "Accessibility service interrupted")
        runOnMain {
            if (status == "running") {
                pauseClicking()
            }
        }
    }

    override fun onUnbind(intent: Intent?): Boolean {
        Log.w(TAG, "Accessibility service unbound")
        stopClicking(targetStatus = "stopped")
        instance = null
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        stopClicking(targetStatus = "stopped")
        instance = null
        super.onDestroy()
    }

    fun startClicking(config: ClickSessionConfig): Boolean {
        if (Looper.myLooper() != Looper.getMainLooper()) {
            mainHandler.post { startClicking(config) }
            return true
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) {
            setError("Gesture dispatch requires Android 7.0 (API 24) or higher.")
            return false
        }

        val activePoints = config.points.filter { it.enabled }
        if (activePoints.isEmpty()) {
            setError("At least one enabled click point is required.")
            return false
        }

        cancelScheduledTick()
        activeConfig = config
        enabledPoints = activePoints
        clickCount = 0
        completedLoops = 0
        currentPointIndex = 0
        lastError = null
        status = "running"
        emitState()

        scheduleNextTick(0L)
        return true
    }

    fun pauseClicking(): Boolean {
        if (Looper.myLooper() != Looper.getMainLooper()) {
            mainHandler.post { pauseClicking() }
            return status == "running"
        }
        if (status != "running") {
            return false
        }
        cancelScheduledTick()
        status = "paused"
        emitState()
        return true
    }

    fun resumeClicking(): Boolean {
        if (Looper.myLooper() != Looper.getMainLooper()) {
            mainHandler.post { resumeClicking() }
            return status == "paused"
        }
        if (status != "paused" || activeConfig == null || enabledPoints.isEmpty()) {
            return false
        }
        lastError = null
        status = "running"
        emitState()
        scheduleNextTick(0L)
        return true
    }

    fun stopClicking(targetStatus: String = "stopped"): Boolean {
        if (Looper.myLooper() != Looper.getMainLooper()) {
            mainHandler.post { stopClicking(targetStatus) }
            return true
        }
        cancelScheduledTick()
        activeConfig = null
        enabledPoints = emptyList()
        clickCount = 0
        completedLoops = 0
        currentPointIndex = 0
        lastError = null
        status = targetStatus
        emitState()
        return true
    }

    fun snapshot(): ClickerRuntimeSnapshot = ClickerRuntimeSnapshot(
        status = status,
        clickCount = clickCount,
        completedLoops = completedLoops,
        currentPointIndex = currentPointIndex,
        lastError = lastError,
    )

    private fun runOnMain(block: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            block()
        } else {
            mainHandler.post(block)
        }
    }

    private fun scheduleNextTick(delayMs: Long) {
        cancelScheduledTick()
        val runnable = Runnable { executeNextTap() }
        pendingRunnable = runnable
        mainHandler.postDelayed(runnable, delayMs.coerceAtLeast(0L))
    }

    private fun cancelScheduledTick() {
        pendingRunnable?.let { mainHandler.removeCallbacks(it) }
        pendingRunnable = null
    }

    private fun executeNextTap() {
        if (status != "running") return
        val config = activeConfig ?: return
        if (enabledPoints.isEmpty()) {
            stopClicking(targetStatus = "stopped")
            return
        }

        if (!config.infiniteLoop && completedLoops >= config.loopCount) {
            finishSessionPreservingCounters()
            return
        }

        val pointIndex = currentPointIndex.coerceIn(0, enabledPoints.lastIndex)
        val point = enabledPoints[pointIndex]
        val dispatched = dispatchTapGesture(point.x, point.y, config.intervalMs)

        if (!dispatched) {
            setError("Failed to dispatch touch gesture at (${point.x}, ${point.y}).")
            return
        }

        clickCount += 1

        val tapDuration = resolveTapDurationMs(config.intervalMs)
        val minNonOverlappingDelayMs = tapDuration + MIN_SAFE_CADENCE_MS
        val isLastPointInLoop = pointIndex >= enabledPoints.lastIndex
        val nextDelayMs: Long
        if (isLastPointInLoop) {
            completedLoops += 1
            currentPointIndex = 0
            if (!config.infiniteLoop && completedLoops >= config.loopCount) {
                finishSessionPreservingCounters()
                return
            }
            nextDelayMs = config.intervalMs.toLong().coerceAtLeast(minNonOverlappingDelayMs)
        } else {
            currentPointIndex = pointIndex + 1
            val configuredDelay = if (config.useCustomDelay) point.delayMs else config.pointDelayMs
            nextDelayMs = configuredDelay.toLong().coerceAtLeast(minNonOverlappingDelayMs)
        }

        emitState()
        scheduleNextTick(nextDelayMs)
    }

    private fun finishSessionPreservingCounters() {
        cancelScheduledTick()
        activeConfig = null
        enabledPoints = emptyList()
        status = "stopped"
        emitState()
    }

    private fun resolveTapDurationMs(intervalMs: Int): Long {
        return DEFAULT_TAP_DURATION_MS
            .coerceAtMost(intervalMs.toLong().coerceAtLeast(MIN_TAP_DURATION_MS))
            .coerceAtLeast(MIN_TAP_DURATION_MS)
    }

    private fun dispatchTapGesture(rawX: Int, rawY: Int, intervalMs: Int): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return false

        val metrics = resources.displayMetrics
        val maxX = (metrics.widthPixels - 1).coerceAtLeast(0)
        val maxY = (metrics.heightPixels - 1).coerceAtLeast(0)
        val clampedX = rawX.coerceIn(0, maxX).toFloat()
        val clampedY = rawY.coerceIn(0, maxY).toFloat()

        val tapDuration = resolveTapDurationMs(intervalMs)

        val path = Path().apply {
            moveTo(clampedX, clampedY)
        }

        val gesture = GestureDescription.Builder()
            .addStroke(GestureDescription.StrokeDescription(path, 0L, tapDuration))
            .build()

        return dispatchGesture(
            gesture,
            object : GestureResultCallback() {
                override fun onCancelled(gestureDescription: GestureDescription?) {
                    Log.w(TAG, "Gesture cancelled at ($clampedX, $clampedY)")
                }
            },
            null,
        )
    }

    private fun setError(message: String) {
        cancelScheduledTick()
        status = "error"
        lastError = message
        emitState()
    }

    private fun emitState() {
        publishSnapshot(snapshot())
    }
}

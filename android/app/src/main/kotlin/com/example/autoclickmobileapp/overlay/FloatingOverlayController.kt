package com.example.autoclickmobileapp.overlay

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import android.util.TypedValue
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import com.example.autoclickmobileapp.accessibility.AutoClickAccessibilityService
import com.example.autoclickmobileapp.accessibility.ClickSessionConfig
import com.example.autoclickmobileapp.accessibility.ClickerRuntimeSnapshot
import kotlin.math.roundToInt

/**
 * Singleton Android system overlay controller managing:
 * - Draggable Play/Pause/Stop/Pick/Markers/Close floating dock
 * - Touch-through numbered target preview markers (FLAG_NOT_TOUCHABLE)
 * - Draggable crosshair coordinate picker with queued offline event delivery
 *
 * All WindowManager operations run synchronously when called on the Main Looper
 * (returning true attachment outcome) and check Settings.canDrawOverlays before attaching.
 */
class FloatingOverlayController private constructor(
    private val context: Context,
) {
    companion object {
        private const val TAG = "FloatingOverlay"
        private const val COLOR_SURFACE = 0xF0151C2C.toInt()
        private const val COLOR_BORDER = 0xFF2A3548.toInt()
        private const val COLOR_PRIMARY = 0xFF38BDF8.toInt()
        private const val COLOR_SUCCESS = 0xFF34D399.toInt()
        private const val COLOR_WARNING = 0xFFFBBF24.toInt()
        private const val COLOR_ERROR = 0xFFF87171.toInt()
        private const val COLOR_TEXT = 0xFFF1F5F9.toInt()
        private const val COLOR_MUTED = 0xFF94A3B8.toInt()
        private const val MARKER_SIZE_DP = 32
        private const val PICKER_RETICLE_DP = 56
        private const val DOCK_BUTTON_SIZE_DP = 36
        private const val MAX_QUEUED_PICKED_POINTS = 20

        @Volatile
        private var sharedInstance: FloatingOverlayController? = null

        fun getInstance(context: Context): FloatingOverlayController {
            return sharedInstance ?: synchronized(this) {
                sharedInstance ?: FloatingOverlayController(context.applicationContext).also {
                    sharedInstance = it
                }
            }
        }
    }

    @Volatile
    private var eventCallback: ((Map<String, Any?>) -> Unit)? = null

    private val mainHandler = Handler(Looper.getMainLooper())
    private val windowManager: WindowManager =
        context.getSystemService(Context.WINDOW_SERVICE) as WindowManager

    @Volatile
    private var latestConfig: ClickSessionConfig? = null

    @Volatile
    private var dockVisible: Boolean = false

    @Volatile
    private var pickerVisible: Boolean = false

    private var markersEnabled: Boolean = true
    private var dockView: View? = null
    private var dockParams: WindowManager.LayoutParams? = null
    private var statusDotView: View? = null
    private var counterTextView: TextView? = null
    private var playPauseButtonView: TextView? = null
    private var markerToggleView: TextView? = null

    private var pickerView: View? = null
    private var pickerParams: WindowManager.LayoutParams? = null
    private var pickerCoordsView: TextView? = null

    private val markerViews = mutableListOf<View>()
    private val pendingPickedPoints = ArrayDeque<Pair<Int, Int>>()

    private val runtimeListener: (ClickerRuntimeSnapshot) -> Unit = { snapshot ->
        runOnMain {
            updateDockRuntimeUi(snapshot)
        }
    }

    fun setEventCallback(callback: ((Map<String, Any?>) -> Unit)?) {
        eventCallback = callback
    }

    fun drainPendingPickedPoints(): List<Map<String, Any?>> {
        synchronized(pendingPickedPoints) {
            if (pendingPickedPoints.isEmpty()) return emptyList()
            val drained = pendingPickedPoints.map { (x, y) ->
                mapOf(
                    "eventType" to "pointPicked",
                    "x" to x,
                    "y" to y,
                )
            }
            pendingPickedPoints.clear()
            return drained
        }
    }

    fun hasOverlayPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Settings.canDrawOverlays(context)
        } else {
            true
        }
    }

    fun isOverlayVisible(): Boolean = dockVisible

    fun isPickerActive(): Boolean = pickerVisible

    fun showOverlay(config: ClickSessionConfig): Boolean {
        if (!hasOverlayPermission()) {
            return false
        }
        latestConfig = config
        return executeOnMainWithResult {
            if (!dockVisible) {
                if (!attachDock()) {
                    return@executeOnMainWithResult false
                }
                AutoClickAccessibilityService.addStateListener(runtimeListener)
            }
            refreshTargetMarkers()
            updateDockRuntimeUi(AutoClickAccessibilityService.currentSnapshot())
            emitOverlayState()
            true
        }
    }

    fun syncConfig(config: ClickSessionConfig): Boolean {
        latestConfig = config
        if (dockVisible) {
            runOnMain {
                refreshTargetMarkers()
            }
        }
        return true
    }

    fun hideOverlay(): Boolean {
        return executeOnMainWithResult {
            AutoClickAccessibilityService.removeStateListener(runtimeListener)
            detachPickerInternal(emit = false)
            clearTargetMarkers()
            detachViewSafe(dockView)
            dockView = null
            dockParams = null
            statusDotView = null
            counterTextView = null
            playPauseButtonView = null
            markerToggleView = null
            dockVisible = false
            emitOverlayState()
            true
        }
    }

    fun startPointPicker(): Boolean {
        if (!hasOverlayPermission()) {
            return false
        }
        return executeOnMainWithResult {
            if (pickerVisible) {
                return@executeOnMainWithResult true
            }
            val attached = attachPicker()
            if (attached) {
                emitOverlayState()
            }
            attached
        }
    }

    fun cancelPointPicker(): Boolean {
        return executeOnMainWithResult {
            detachPickerInternal(emit = true)
            true
        }
    }

    fun overlayStateMap(error: String? = null): Map<String, Any?> = mapOf(
        "eventType" to "overlayState",
        "overlayVisible" to dockVisible,
        "pickerActive" to pickerVisible,
        "lastError" to error,
    )

    private fun runOnMain(block: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            block()
        } else {
            mainHandler.post(block)
        }
    }

    private fun executeOnMainWithResult(block: () -> Boolean): Boolean {
        return if (Looper.myLooper() == Looper.getMainLooper()) {
            block()
        } else {
            mainHandler.post { block() }
            true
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

    @SuppressLint("ClickableViewAccessibility")
    private fun attachDock(): Boolean {
        val metrics = context.resources.displayMetrics
        val container = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(10), dp(8), dp(10), dp(8))
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(999).toFloat()
                setColor(COLOR_SURFACE)
                setStroke(dp(1), COLOR_BORDER)
            }
            elevation = dp(6).toFloat()
        }

        val dragHandle = TextView(context).apply {
            text = "≡"
            setTextColor(COLOR_MUTED)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
            setPadding(dp(6), dp(4), dp(8), dp(4))
            contentDescription = "Drag floating controls"
        }

        val statusDot = View(context).apply {
            layoutParams = LinearLayout.LayoutParams(dp(10), dp(10)).apply {
                marginEnd = dp(6)
            }
            background = circleDrawable(COLOR_PRIMARY)
        }
        statusDotView = statusDot

        val counterText = TextView(context).apply {
            text = "0"
            setTextColor(COLOR_TEXT)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            typeface = Typeface.DEFAULT_BOLD
            setPadding(0, 0, dp(8), 0)
        }
        counterTextView = counterText

        val playPauseBtn = buildActionButton("▶", COLOR_PRIMARY) {
            handlePlayPauseFromDock()
        }
        playPauseButtonView = playPauseBtn

        val stopBtn = buildActionButton("■", COLOR_ERROR) {
            AutoClickAccessibilityService.getInstance()?.stopClicking()
        }

        val pickBtn = buildActionButton("+", COLOR_SUCCESS) {
            val status = AutoClickAccessibilityService.currentSnapshot().status
            if (status == "running" || status == "paused") {
                emitOverlayState("Stop the active session before picking a new point.")
            } else if (pickerVisible) {
                detachPickerInternal(emit = true)
            } else {
                if (attachPicker()) {
                    emitOverlayState()
                }
            }
        }

        val markerBtn = buildActionButton("◎", COLOR_TEXT) {
            markersEnabled = !markersEnabled
            refreshTargetMarkers()
            markerToggleView?.alpha = if (markersEnabled) 1.0f else 0.45f
        }.apply {
            alpha = if (markersEnabled) 1.0f else 0.45f
        }
        markerToggleView = markerBtn

        val closeBtn = buildActionButton("✕", COLOR_MUTED) {
            AutoClickAccessibilityService.getInstance()?.stopClicking()
            hideOverlay()
        }

        container.addView(dragHandle)
        container.addView(statusDot)
        container.addView(counterText)
        container.addView(playPauseBtn)
        container.addView(stopBtn)
        container.addView(pickBtn)
        container.addView(markerBtn)
        container.addView(closeBtn)

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            overlayWindowType(),
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = dp(16)
            y = (metrics.heightPixels * 0.18f).roundToInt()
        }

        attachDragListener(dragHandle, container, params)

        return try {
            windowManager.addView(container, params)
            dockView = container
            dockParams = params
            dockVisible = true
            true
        } catch (ex: Exception) {
            Log.e(TAG, "Failed to attach floating dock: ${ex.message}")
            dockVisible = false
            emitOverlayState("Unable to display floating overlay: ${ex.message}")
            false
        }
    }

    @SuppressLint("ClickableViewAccessibility")
    private fun attachPicker(): Boolean {
        val initialMetrics = context.resources.displayMetrics
        val reticlePx = dp(PICKER_RETICLE_DP)

        val root = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
        }

        val reticle = FrameLayout(context).apply {
            layoutParams = LinearLayout.LayoutParams(reticlePx, reticlePx)
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(0x3338BDF8)
                setStroke(dp(2), COLOR_PRIMARY)
            }
        }

        val centerPin = View(context).apply {
            layoutParams = FrameLayout.LayoutParams(dp(8), dp(8), Gravity.CENTER)
            background = circleDrawable(COLOR_ERROR)
        }
        reticle.addView(centerPin)

        val coordsLabel = TextView(context).apply {
            setTextColor(COLOR_TEXT)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
            typeface = Typeface.MONOSPACE
            setPadding(dp(8), dp(4), dp(8), dp(4))
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(8).toFloat()
                setColor(COLOR_SURFACE)
                setStroke(dp(1), COLOR_BORDER)
            }
        }
        pickerCoordsView = coordsLabel

        val controlsRow = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            setPadding(0, dp(4), 0, 0)
        }

        val confirmBtn = buildActionButton("✓", COLOR_SUCCESS) {
            val (px, py) = computePickerCenterCoordinates()
            detachPickerInternal(emit = false)
            deliverPickedPoint(px, py)
            emitOverlayState()
        }

        val cancelBtn = buildActionButton("✕", COLOR_ERROR) {
            detachPickerInternal(emit = true)
        }

        controlsRow.addView(confirmBtn)
        controlsRow.addView(cancelBtn)

        root.addView(reticle)
        root.addView(coordsLabel)
        root.addView(controlsRow)

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            overlayWindowType(),
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = ((initialMetrics.widthPixels - reticlePx) / 2).coerceAtLeast(0)
            y = ((initialMetrics.heightPixels - reticlePx) / 2).coerceAtLeast(0)
        }

        var initialX = 0
        var initialY = 0
        var touchStartX = 0f
        var touchStartY = 0f

        reticle.setOnTouchListener { _, event ->
            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    initialX = params.x
                    initialY = params.y
                    touchStartX = event.rawX
                    touchStartY = event.rawY
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    // Read fresh DisplayMetrics on every move to handle portrait/landscape rotation.
                    val metrics = context.resources.displayMetrics
                    val effectiveW = root.width.coerceAtLeast(reticlePx)
                    val effectiveH = root.height.coerceAtLeast(reticlePx)
                    val maxX = (metrics.widthPixels - effectiveW).coerceAtLeast(0)
                    val maxY = (metrics.heightPixels - effectiveH).coerceAtLeast(0)
                    params.x = (initialX + (event.rawX - touchStartX).roundToInt()).coerceIn(0, maxX)
                    params.y = (initialY + (event.rawY - touchStartY).roundToInt()).coerceIn(0, maxY)
                    updateViewLayoutSafe(root, params)
                    updatePickerCoordsLabel()
                    true
                }
                else -> false
            }
        }

        return try {
            windowManager.addView(root, params)
            pickerView = root
            pickerParams = params
            pickerVisible = true
            updatePickerCoordsLabel()
            root.post { updatePickerCoordsLabel() }
            true
        } catch (ex: Exception) {
            Log.e(TAG, "Failed to attach coordinate picker: ${ex.message}")
            pickerVisible = false
            emitOverlayState("Unable to display coordinate picker: ${ex.message}")
            false
        }
    }

    private fun deliverPickedPoint(x: Int, y: Int) {
        val cb = eventCallback
        if (cb != null) {
            cb.invoke(
                mapOf(
                    "eventType" to "pointPicked",
                    "x" to x,
                    "y" to y,
                ),
            )
        } else {
            synchronized(pendingPickedPoints) {
                while (pendingPickedPoints.size >= MAX_QUEUED_PICKED_POINTS) {
                    pendingPickedPoints.removeFirst()
                }
                pendingPickedPoints.addLast(Pair(x, y))
            }
        }
    }

    private fun computePickerCenterCoordinates(): Pair<Int, Int> {
        val metrics = context.resources.displayMetrics
        val maxX = (metrics.widthPixels - 1).coerceAtLeast(0)
        val maxY = (metrics.heightPixels - 1).coerceAtLeast(0)
        val params = pickerParams ?: return Pair(maxX / 2, maxY / 2)
        val halfReticle = dp(PICKER_RETICLE_DP) / 2
        val viewWidth = pickerView?.width?.takeIf { it > 0 } ?: dp(PICKER_RETICLE_DP)
        val centerX = (params.x + (viewWidth / 2)).coerceIn(0, maxX)
        val centerY = (params.y + halfReticle).coerceIn(0, maxY)
        return Pair(centerX, centerY)
    }

    private fun updatePickerCoordsLabel() {
        val (px, py) = computePickerCenterCoordinates()
        pickerCoordsView?.text = "($px, $py)"
    }

    private fun detachPickerInternal(emit: Boolean) {
        detachViewSafe(pickerView)
        pickerView = null
        pickerParams = null
        pickerCoordsView = null
        val wasVisible = pickerVisible
        pickerVisible = false
        if (emit && wasVisible) {
            emitOverlayState()
        }
    }

    private fun refreshTargetMarkers() {
        clearTargetMarkers()
        if (!dockVisible || !markersEnabled || !hasOverlayPermission()) {
            return
        }
        val config = latestConfig ?: return
        val enabled = config.points.filter { it.enabled }
        if (enabled.isEmpty()) return

        val metrics = context.resources.displayMetrics
        val markerPx = dp(MARKER_SIZE_DP)
        val halfMarker = markerPx / 2
        val maxX = (metrics.widthPixels - markerPx).coerceAtLeast(0)
        val maxY = (metrics.heightPixels - markerPx).coerceAtLeast(0)

        enabled.forEachIndexed { idx, point ->
            val pin = TextView(context).apply {
                text = "${idx + 1}"
                gravity = Gravity.CENTER
                setTextColor(Color.WHITE)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
                typeface = Typeface.DEFAULT_BOLD
                background = GradientDrawable().apply {
                    shape = GradientDrawable.OVAL
                    setColor(0x9938BDF8.toInt())
                    setStroke(dp(2), Color.WHITE)
                }
            }

            // FLAG_NOT_TOUCHABLE ensures dispatched tap gestures pass directly to the target app below.
            val params = WindowManager.LayoutParams(
                markerPx,
                markerPx,
                overlayWindowType(),
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                    WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
                PixelFormat.TRANSLUCENT,
            ).apply {
                gravity = Gravity.TOP or Gravity.START
                x = (point.x - halfMarker).coerceIn(0, maxX)
                y = (point.y - halfMarker).coerceIn(0, maxY)
            }

            try {
                windowManager.addView(pin, params)
                markerViews.add(pin)
            } catch (ex: Exception) {
                Log.w(TAG, "Failed to attach marker #${idx + 1}: ${ex.message}")
            }
        }
    }

    private fun clearTargetMarkers() {
        for (marker in markerViews) {
            detachViewSafe(marker)
        }
        markerViews.clear()
    }

    private fun handlePlayPauseFromDock() {
        val service = AutoClickAccessibilityService.getInstance()
        if (service == null) {
            val hint = if (AutoClickAccessibilityService.isEnabledInSettings(context)) {
                "Accessibility is enabled in Settings but not connected. Toggle Auto Clicker off and on."
            } else {
                "Accessibility Service is disabled. Enable Auto Clicker in Android Settings."
            }
            emitOverlayState(hint)
            return
        }

        val currentStatus = service.snapshot().status
        when (currentStatus) {
            "running" -> service.pauseClicking()
            "paused" -> service.resumeClicking()
            else -> {
                val cfg = latestConfig
                if (cfg == null) {
                    emitOverlayState("No click configuration synced to overlay.")
                    return
                }
                if (cfg.points.none { it.enabled }) {
                    emitOverlayState("Enable at least one click point before starting.")
                    return
                }
                if (pickerVisible) {
                    detachPickerInternal(emit = false)
                    emitOverlayState()
                }
                service.startClicking(cfg)
            }
        }
    }

    private fun updateDockRuntimeUi(snapshot: ClickerRuntimeSnapshot) {
        if (!dockVisible) return
        counterTextView?.text = "${snapshot.clickCount}"

        val dotColor = when (snapshot.status) {
            "running" -> COLOR_SUCCESS
            "paused" -> COLOR_WARNING
            "error" -> COLOR_ERROR
            else -> COLOR_PRIMARY
        }
        statusDotView?.background = circleDrawable(dotColor)

        val playLabel = if (snapshot.status == "running") "❚❚" else "▶"
        playPauseButtonView?.text = playLabel
    }

    @SuppressLint("ClickableViewAccessibility")
    private fun buildActionButton(
        symbol: String,
        tintColor: Int,
        onClick: () -> Unit,
    ): TextView {
        return TextView(context).apply {
            text = symbol
            gravity = Gravity.CENTER
            setTextColor(tintColor)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            typeface = Typeface.DEFAULT_BOLD
            val size = dp(DOCK_BUTTON_SIZE_DP)
            layoutParams = LinearLayout.LayoutParams(size, size).apply {
                marginStart = dp(4)
            }
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(0x26FFFFFF)
            }
            setOnTouchListener { v, event ->
                when (event.action) {
                    MotionEvent.ACTION_DOWN -> {
                        v.animate().scaleX(0.92f).scaleY(0.92f).setDuration(90L).start()
                    }
                    MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                        v.animate().scaleX(1.0f).scaleY(1.0f).setDuration(110L).start()
                    }
                }
                false
            }
            setOnClickListener { v ->
                v.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY)
                onClick()
            }
        }
    }

    @SuppressLint("ClickableViewAccessibility")
    private fun attachDragListener(
        handle: View,
        rootView: View,
        params: WindowManager.LayoutParams,
    ) {
        var initialX = 0
        var initialY = 0
        var touchStartX = 0f
        var touchStartY = 0f

        handle.setOnTouchListener { _, event ->
            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    initialX = params.x
                    initialY = params.y
                    touchStartX = event.rawX
                    touchStartY = event.rawY
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    // Read fresh DisplayMetrics on every move to handle screen rotation safely.
                    val metrics = context.resources.displayMetrics
                    val maxX = (metrics.widthPixels - rootView.width.coerceAtLeast(dp(64))).coerceAtLeast(0)
                    val maxY = (metrics.heightPixels - rootView.height.coerceAtLeast(dp(44))).coerceAtLeast(0)
                    params.x = (initialX + (event.rawX - touchStartX).roundToInt()).coerceIn(0, maxX)
                    params.y = (initialY + (event.rawY - touchStartY).roundToInt()).coerceIn(0, maxY)
                    updateViewLayoutSafe(rootView, params)
                    true
                }
                else -> false
            }
        }
    }

    private fun circleDrawable(color: Int): GradientDrawable {
        return GradientDrawable().apply {
            shape = GradientDrawable.OVAL
            setColor(color)
        }
    }

    private fun updateViewLayoutSafe(view: View, params: WindowManager.LayoutParams) {
        try {
            if (view.isAttachedToWindow) {
                windowManager.updateViewLayout(view, params)
            }
        } catch (ex: Exception) {
            Log.w(TAG, "updateViewLayout skipped: ${ex.message}")
        }
    }

    private fun detachViewSafe(view: View?) {
        if (view == null) return
        try {
            if (view.isAttachedToWindow) {
                windowManager.removeViewImmediate(view)
            }
        } catch (ex: Exception) {
            Log.w(TAG, "removeView skipped: ${ex.message}")
        }
    }

    private fun emitOverlayState(error: String? = null) {
        eventCallback?.invoke(overlayStateMap(error))
    }

    private fun dp(value: Int): Int {
        return TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value.toFloat(),
            context.resources.displayMetrics,
        ).roundToInt()
    }
}

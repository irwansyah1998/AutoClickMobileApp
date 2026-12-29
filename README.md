# Auto Clicker (`AutoClickMobileApp`)

An Android-first Flutter application with a native Kotlin Accessibility Service (`dispatchGesture`, Android 7.0+ / API 24+) and a native `WindowManager` Floating Overlay system for user-configured multi-point tap automation.

## Architecture

- **Flutter (`lib/`)**:
  - `lib/core/` — constants, Material 3 dark theme (`CardThemeData`), validators.
  - `lib/data/` — immutable `ClickConfiguration`, collision-free `ClickPoint`, resilient `SettingsStorage` (`shared_preferences`).
  - `lib/services/` — `NativeBridgeClient` interface & `NativeBridgeService` (`MethodChannel` + single cached broadcast `EventChannel`).
  - `lib/features/clicker/` — typed `NativeBridgeEvent` (`runtimeState`, `overlayState`, `pointPicked`), reactive `ClickerViewModel` (`ChangeNotifier`), and lifecycle-aware `HomePage` dashboard with Android permissions card, Floating Overlay controls, live telemetry, timing/loop editor, and click-point manager.
- **Android Native (`android/app/src/main/kotlin/com/example/autoclickmobileapp/`)**:
  - `accessibility/AutoClickAccessibilityService.kt` — gesture-based tap scheduler (`dispatchGesture`), screen-bounds clamping, non-overlapping tap cadence, pause/resume/stop state machine, and thread-safe multi-listener telemetry (`CopyOnWriteArraySet`).
  - `overlay/FloatingOverlayController.kt` — singleton `WindowManager` controller providing:
    - Draggable floating control dock (`≡` drag handle, live status dot & click counter, `▶`/`❚❚` Play/Pause, `■` Stop, `+` Pick Target, `◎` Toggle Markers, `✕` Close).
    - Touch-through numbered target markers (`FLAG_NOT_TOUCHABLE | FLAG_NOT_FOCUSABLE`) so dispatched taps pass straight to the target app underneath.
    - Draggable floating crosshair coordinate picker with live `(x, y)` readout and `✓`/`✕` confirmation emitting `pointPicked` events directly back to Flutter.
  - `bridge/NativeBridge.kt` — strict payload validation, live permission checks (`Settings.Secure`, `Settings.canDrawOverlays`), Android Settings launchers, overlay orchestration, and `EventChannel` state streaming.
  - `MainActivity.kt` — attaches and cleanly detaches `NativeBridge` with the Flutter engine lifecycle without duplicating active overlay windows across Activity recreation.

## Flutter <-> Android Native Contract

### MethodChannel (`autoclickmobileapp/native`)

| Method | Arguments | Return | Purpose |
| :--- | :--- | :--- | :--- |
| `checkAccessibility` | none | `bool` | Checks live `AutoClickAccessibilityService` & `Settings.Secure` state |
| `checkOverlayPermission` | none | `bool` | Checks `Settings.canDrawOverlays(context)` |
| `openAccessibilitySettings` | none | `bool` | Launches Android Accessibility Settings |
| `openOverlaySettings` | none | `bool` | Launches per-app Display Over Other Apps Settings |
| `startClicker` | `ClickConfiguration` map | `bool` | Validates payload & starts native gesture loop |
| `pauseClicker` | none | `bool` | Pauses active loop preserving click/loop counters |
| `resumeClicker` | none | `bool` | Resumes a paused loop |
| `stopClicker` | none | `bool` | Cancels all scheduled taps and resets runtime state |
| `getRuntimeState` | none | `Map` | Returns current `{eventType, status, clickCount, completedLoops, currentPointIndex, lastError}` |
| `showOverlay` | `ClickConfiguration` map | `bool` | Validates overlay permission + config and attaches floating control bar & target markers |
| `hideOverlay` | none | `bool` | Cleanly removes floating control bar, picker, and all target markers |
| `isOverlayVisible` | none | `bool` | Returns whether the floating dock is currently attached |
| `isPickerActive` | none | `bool` | Returns whether the floating crosshair coordinate picker is currently active |
| `syncOverlayConfig` | `ClickConfiguration` map | `bool` | Syncs latest points/timing to the overlay dock and refreshes target markers |
| `startPointPicker` | none | `bool` | Displays the draggable crosshair reticle over any app to capture `(x, y)` |
| `cancelPointPicker` | none | `bool` | Dismisses the crosshair picker without saving a point |

### EventChannel (`autoclickmobileapp/events`)

Streams real-time typed `Map` events:
- `eventType = "runtimeState"`: `{status, clickCount, completedLoops, currentPointIndex, lastError}`
- `eventType = "overlayState"`: `{overlayVisible, pickerActive, lastError}`
- `eventType = "pointPicked"`: `{x, y}` (automatically validated, saved to `SettingsStorage`, and synced back to target markers)

## Security & Privacy Model

- `android:canRetrieveWindowContent="false"` in `accessibility_service_config.xml`: the service **never reads** screen text, passwords, or view hierarchy nodes.
- Only dispatches user-configured tap coordinates via Android `GestureDescription` (`android:canPerformGestures="true"`).
- All `WindowManager` overlay attachments explicitly check `Settings.canDrawOverlays(context)` first, use `TYPE_APPLICATION_OVERLAY` on Android 8+, and run on the main looper with idempotent `removeViewImmediate` cleanup.
- Target markers use `FLAG_NOT_TOUCHABLE` so they never hijack clicks or block emergency taps.
- `android:allowBackup="false"` and unused `FOREGROUND_SERVICE` permission removed.

## Local Development & Verification

```powershell
flutter pub get
flutter analyze
flutter test
```

For Android APK compilation (requires JDK 17 and Android SDK):

```powershell
flutter build apk --debug
```

package org.everyfin

import android.content.Context
import android.hardware.input.InputManager
import android.os.Handler
import android.os.Looper
import android.view.InputDevice
import android.view.KeyEvent
import android.view.MotionEvent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** TV remotes can report a keyboard, a d-pad and game buttons together. */
fun hasStick(sources: Int, xRange: Float, yRange: Float) =
    sources and InputDevice.SOURCE_JOYSTICK == InputDevice.SOURCE_JOYSTICK && xRange > 0 && yRange > 0

private fun InputDevice.hasStick(): Boolean = hasStick(
    sources,
    getMotionRange(MotionEvent.AXIS_X, InputDevice.SOURCE_JOYSTICK)?.range ?: 0f,
    getMotionRange(MotionEvent.AXIS_Y, InputDevice.SOURCE_JOYSTICK)?.range ?: 0f,
)

fun isPadKey(key: Int) = when (key) {
    KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_DPAD_DOWN, KeyEvent.KEYCODE_DPAD_LEFT, KeyEvent.KEYCODE_DPAD_RIGHT,
    KeyEvent.KEYCODE_BUTTON_A, KeyEvent.KEYCODE_BUTTON_B, KeyEvent.KEYCODE_BUTTON_X, KeyEvent.KEYCODE_BUTTON_Y,
    KeyEvent.KEYCODE_BUTTON_L1, KeyEvent.KEYCODE_BUTTON_R1, KeyEvent.KEYCODE_BUTTON_L2, KeyEvent.KEYCODE_BUTTON_R2,
    KeyEvent.KEYCODE_BUTTON_START, KeyEvent.KEYCODE_BUTTON_SELECT -> true
    else -> false
}

/** One device number, then six values for each sample, oldest first. The last sample is the current one. */
fun motionBatch(id: Int, historySize: Int, value: (sample: Int, axis: Int) -> Float) =
    buildList<Number>(1 + 6 * (historySize + 1)) {
        add(id)
        for (sample in 0..historySize) {
            fun axis(code: Int) = value(sample, code)
            add(axis(MotionEvent.AXIS_X))
            add(axis(MotionEvent.AXIS_Y))
            add(axis(MotionEvent.AXIS_HAT_X))
            add(axis(MotionEvent.AXIS_HAT_Y))
            // Xbox pads have no key for these. Which pair a pad uses depends on its driver.
            add(maxOf(axis(MotionEvent.AXIS_LTRIGGER), axis(MotionEvent.AXIS_BRAKE)))
            add(maxOf(axis(MotionEvent.AXIS_RTRIGGER), axis(MotionEvent.AXIS_GAS)))
        }
    }

/** Before Flutter combines equal keys of different devices and loses FLAG_CANCELED. */
class Gamepads(app: Context, messenger: BinaryMessenger) : InputManager.InputDeviceListener {
    private val channel = MethodChannel(messenger, "client/gamepads")
    private val inputs = app.getSystemService(InputManager::class.java)

    init {
        inputs.registerInputDeviceListener(this, Handler(Looper.getMainLooper()))
    }

    fun close() = inputs.unregisterInputDeviceListener(this)

    override fun onInputDeviceAdded(id: Int) = Unit

    override fun onInputDeviceChanged(id: Int) = Unit

    override fun onInputDeviceRemoved(id: Int) = channel.invokeMethod("cancel", id)

    fun take(event: KeyEvent): Boolean {
        if (!isPadKey(event.keyCode) || event.device?.hasStick() != true) return false
        if (event.flags and KeyEvent.FLAG_FALLBACK != 0) return true

        val id = event.deviceId
        when {
            event.isCanceled -> channel.invokeMethod("cancel", id)
            event.action == KeyEvent.ACTION_UP -> channel.invokeMethod("up", listOf(id, event.keyCode))
            event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0 ->
                channel.invokeMethod("down", listOf(id, event.keyCode))
        }
        return true
    }

    /** Consume motion here, before Android makes arrow keys from the axes of different devices. */
    fun take(event: MotionEvent): Boolean {
        if (!event.isFromSource(InputDevice.SOURCE_JOYSTICK) || event.device?.hasStick() != true) return false

        when (event.actionMasked) {
            MotionEvent.ACTION_CANCEL -> channel.invokeMethod("cancel", event.deviceId)
            MotionEvent.ACTION_MOVE -> {
                val history = event.historySize
                val batch = motionBatch(event.deviceId, history) { sample, axis ->
                    if (sample < history) event.getHistoricalAxisValue(axis, sample) else event.getAxisValue(axis)
                }
                channel.invokeMethod("motion", batch)
            }
        }
        return true
    }
}

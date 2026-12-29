package org.everyfin

import android.view.InputDevice
import android.view.KeyEvent
import android.view.MotionEvent
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class GamepadsTest {
    @Test
    fun `a short press of the cross comes before the current neutral sample`() {
        val batch = motionBatch(4, 2) { sample, axis ->
            when (axis) {
                MotionEvent.AXIS_HAT_Y -> if (sample == 0) -1f else 0f
                MotionEvent.AXIS_BRAKE -> if (sample == 1) 1f else 0f
                MotionEvent.AXIS_RTRIGGER -> if (sample == 2) 1f else 0f
                else -> 0f
            }
        }
        assertEquals(
            listOf<Number>(
                4,
                0f, 0f, 0f, -1f, 0f, 0f,
                0f, 0f, 0f, 0f, 1f, 0f,
                0f, 0f, 0f, 0f, 0f, 1f,
            ),
            batch,
        )
    }

    @Test
    fun `a Shield remote with keyboard, d-pad and gamepad sources keeps its arrows and Select`() {
        assertFalse(hasStick(0x701, 0f, 0f))
        assertFalse(hasStick(0x701, 2f, 2f))
        assertFalse(hasStick(InputDevice.SOURCE_GAMEPAD, 0f, 0f))
    }

    @Test
    fun `both stick axes must be present even on a device advertising a joystick`() {
        val combined = InputDevice.SOURCE_JOYSTICK or 0x701
        assertFalse(hasStick(combined, 0f, 0f))
        assertFalse(hasStick(combined, 2f, 0f))
        assertFalse(hasStick(combined, 0f, 2f))
        assertTrue(hasStick(combined, 2f, 2f))
        assertTrue(hasStick(InputDevice.SOURCE_JOYSTICK, 2f, 2f))
        assertTrue(isPadKey(KeyEvent.KEYCODE_BUTTON_A))
        assertTrue(isPadKey(KeyEvent.KEYCODE_BUTTON_SELECT))
        assertTrue(isPadKey(KeyEvent.KEYCODE_DPAD_DOWN))
        assertFalse(isPadKey(KeyEvent.KEYCODE_VOLUME_UP))
    }
}

package org.everyfin

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AppIconsTest {
    @Test
    fun `opens and closes only the doors of the home screen for another icon`() {
        assertTrue(isIconDoor("org.everyfin.icon.sunset"))
        for (other in listOf("org.everyfin.CarDoor", "org.everyfin.MainActivity")) {
            assertFalse(other, isIconDoor(other))
        }
    }
}

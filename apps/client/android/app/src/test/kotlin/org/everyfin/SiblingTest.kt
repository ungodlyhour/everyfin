package org.everyfin

import org.junit.Assert.assertEquals
import org.junit.Test

class SiblingTest {
    @Test
    fun `each of the two apps knows the other one by its name, also those for development`() {
        val pairs = mapOf("org.everyfin" to "org.everyfin.car", "org.everyfin.rig" to "org.everyfin.rig.car")

        for ((usual, car) in pairs) {
            assertEquals(car, findSibling(usual))
            assertEquals(usual, findSibling(car))
        }
    }
}

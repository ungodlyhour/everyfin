package org.everyfin

import org.junit.Assert.assertEquals
import org.junit.Test

class DrawingTest {
    @Test
    fun `a Shield draws without Impeller`() = assertEquals(listOf("--enable-impeller=false"), findEngineFlags("NVIDIA"))

    @Test
    fun `everything else draws as Flutter likes`() {
        for (maker in listOf("Google", "Philips", "Amazon", "")) {
            assertEquals(maker, emptyList<String>(), findEngineFlags(maker))
        }
    }
}

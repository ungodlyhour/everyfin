package org.everyfin

import org.junit.Assert.assertEquals
import org.junit.Test

class NightsTest {
    private val later = NightNews(next = 1_800_000, isLoading = false, isRunning = false, mayCost = false)
    private val loading = NightNews(next = null, isLoading = true, isRunning = true, mayCost = false)

    @Test
    fun `reads what Dart says`() {
        val said = mapOf("next" to 1_800_000L, "isLoading" to false, "isRunning" to false, "mayCost" to false)

        assertEquals(later, NightNews.read(said))
        // A small number comes as one of 32 bits.
        assertEquals(later, NightNews.read(said + ("next" to 1_800_000)))
        assertEquals(loading, NightNews.read(said + mapOf("next" to null, "isLoading" to true, "isRunning" to true)))
    }

    @Test
    fun `tells Android when to begin, and nothing twice`() {
        val order = NightOrder(at = 1_800_000, mayCost = false)

        assertEquals(order, nextNight(null, later, isRunning = false))
        assertEquals(null, nextNight(order, later, isRunning = false))
        assertEquals(order.copy(at = 3_600_000), nextNight(order, later.copy(next = 3_600_000), isRunning = false))
        assertEquals(order.copy(mayCost = true), nextNight(order, later.copy(mayCost = true), isRunning = false))
    }

    @Test
    fun `loads what is made as soon as Android can, whenever the next one is ready`() {
        val order = NightOrder(at = 0, mayCost = false)

        assertEquals(order, nextNight(NightOrder(at = 1_800_000, mayCost = false), loading, isRunning = false))
        assertEquals(order, nextNight(null, loading.copy(next = 1_800_000), isRunning = false))
        // Android waits longer each time that nothing came of it.
        assertEquals(null, nextNight(order, loading.copy(isRunning = false), isRunning = false))
    }

    @Test
    fun `leaves alone what runs`() {
        assertEquals(null, nextNight(NightOrder(at = 1_800_000, mayCost = false), loading.copy(mayCost = true), isRunning = true))
    }
}

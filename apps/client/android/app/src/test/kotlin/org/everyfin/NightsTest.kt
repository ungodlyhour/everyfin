package org.everyfin

import org.junit.Assert.assertEquals
import org.junit.Test
import java.util.Calendar
import java.util.TimeZone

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

    private fun at(zone: String, day: Int, hour: Int, minute: Int = 0) = Calendar.getInstance(TimeZone.getTimeZone(zone)).apply {
        clear()
        set(2026, Calendar.DECEMBER, day, hour, minute)
    }

    @Test
    fun `says by day what has come`() {
        listOf(7 to 0, 12 to 30, 21 to 59).forEach { (hour, minute) ->
            assertEquals(null, findMorning(at("Europe/Berlin", day = 28, hour, minute)))
        }
    }

    @Test
    fun `waits for the next morning at night, where the phone is by then`() {
        val seven = at("Europe/Berlin", day = 28, hour = 7)
        val abroad = at("America/New_York", day = 28, hour = 7).timeInMillis

        assertEquals(seven.timeInMillis, findMorning(at("Europe/Berlin", day = 28, hour = 0)))
        assertEquals(seven.timeInMillis, findMorning(at("Europe/Berlin", day = 28, hour = 6, minute = 59)))
        assertEquals(abroad, findMorning(at("America/New_York", day = 27, hour = 22)))
        // It was to be said at seven in Berlin.
        assertEquals(abroad, findMorning(seven.apply { timeZone = TimeZone.getTimeZone("America/New_York") }))
    }

    @Test
    fun `waits for the first of January on the last evening of a year`() {
        val morning = Calendar.getInstance(TimeZone.getTimeZone("Europe/Berlin")).apply {
            clear()
            set(2027, Calendar.JANUARY, 1, 7, 0)
        }

        assertEquals(morning.timeInMillis, findMorning(at("Europe/Berlin", day = 31, hour = 23)))
    }
}

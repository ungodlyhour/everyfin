package org.everyfin

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Messages of a test card of ours, made with x265 and hdr10plus_tool: HDR10+, the brightness of a film, and its colours. */
private const val BRIGHTNESS_OF_PICTURE =
    "31b5003c0001040140000003008b4c41ff1bd601036408000c28db205000acc800e190036e581032d02a6af848f318e1b40000"
private const val HDR10_PLUS = "04$BRIGHTNESS_OF_PICTURE"
private const val HIDDEN = "05$BRIGHTNESS_OF_PICTURE"
private const val BRIGHTNESS = "900403e80096"
private const val COLOURS = "891833c286c41d4c0bb884d03e803d134042009896800000030001"

private fun unitOf(vararg messages: String) = "4e01${messages.joinToString("")}80".hexToByteArray()

class Hdr10PlusTest {
    @Test
    fun `a unit with nothing else can go`() {
        assertFalse(hideHdr10Plus(unitOf(HDR10_PLUS), unitOf(HDR10_PLUS).size))
        assertFalse(hideHdr10Plus(unitOf(HDR10_PLUS, HDR10_PLUS), unitOf(HDR10_PLUS, HDR10_PLUS).size))
    }

    @Test
    fun `among others it becomes a message that nobody reads, and those stay as they are`() {
        val messages = listOf(COLOURS, HDR10_PLUS, BRIGHTNESS)
        for (order in listOf(messages, messages.reversed(), listOf(HDR10_PLUS, COLOURS, HDR10_PLUS))) {
            val unit = unitOf(*order.toTypedArray())

            assertTrue(hideHdr10Plus(unit, unit.size))

            assertArrayEquals(unitOf(*order.map { if (it == HDR10_PLUS) HIDDEN else it }.toTypedArray()), unit)
        }
    }

    @Test
    fun `leaves everything else alone`() {
        val captions = "0406b50031474139"
        val text = "05ff04${"41".repeat(255 + 4)}"
        for (messages in listOf(arrayOf(COLOURS), arrayOf(BRIGHTNESS), arrayOf(captions), arrayOf(text, BRIGHTNESS), arrayOf())) {
            val unit = unitOf(*messages)

            assertTrue(hideHdr10Plus(unit, unit.size))

            assertArrayEquals(unitOf(*messages), unit)
        }
    }

    @Test
    fun `finds it in any place, and nothing else`() {
        for (messages in listOf(arrayOf(HDR10_PLUS), arrayOf(COLOURS, HDR10_PLUS), arrayOf(HDR10_PLUS, BRIGHTNESS))) {
            assertTrue(hasHdr10Plus(unitOf(*messages), unitOf(*messages).size))
        }
        for (messages in listOf(arrayOf(COLOURS, BRIGHTNESS), arrayOf(HIDDEN), arrayOf())) {
            assertFalse(hasHdr10Plus(unitOf(*messages), unitOf(*messages).size))
        }
    }

    @Test
    fun `reads no further than the unit goes, however damaged`() {
        val whole = unitOf(COLOURS, HDR10_PLUS, "ff".repeat(9))
        for (length in 0..whole.size) {
            val room = whole.copyOf()

            hideHdr10Plus(room, length)

            assertEquals("$length", whole.drop(length), room.drop(length))
        }
    }
}

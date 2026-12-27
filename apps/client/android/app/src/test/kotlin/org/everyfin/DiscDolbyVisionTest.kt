package org.everyfin

import java.nio.ByteBuffer
import org.everyfin.DiscDolbyVision.NO_ROOM
import org.everyfin.DiscDolbyVision.OTHER_PROFILE
import org.everyfin.DiscDolbyVision.UNREADABLE
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

private const val ROOM = 4096

/** The checksum and the byte after it, at the end of what is in a unit. */
private const val END = 5

private class Example(val name: String, val ofDisc: ByteArray, val expected: ByteArray)

/** With the library itself, as it is built for this PC. */
class DiscDolbyVisionTest {
    private val examples = javaClass.getResource("/rpus.txt")!!.readText().trim().lines().filter { !it.startsWith("#") }.map {
        val (name, ofDisc, expected) = it.split(" ")
        Example(name, ofDisc.hexToByteArray(), expected.hexToByteArray())
    }
    private val unit = examples.first().ofDisc

    private fun direct(bytes: ByteArray): ByteBuffer = ByteBuffer.allocateDirect(bytes.size).put(0, bytes)

    private fun ByteBuffer.read(from: Int, length: Int) = ByteArray(length).also { get(from, it) }

    private fun answerTo(unit: ByteArray) = DiscDolbyVision.rewrite(direct(unit), 0, unit.size, ByteBuffer.allocateDirect(ROOM), 0)

    @Before
    fun load() = assertTrue(DiscDolbyVision.isThere)

    @Test
    fun `a copy of the app without the library says so`() = assertFalse(DiscDolbyVision.load("nowhere"))

    @Test
    fun `makes the same of it as dovi_tool`() {
        for (example in examples) {
            val to = ByteBuffer.allocateDirect(ROOM)
            val length = DiscDolbyVision.rewrite(direct(example.ofDisc), 0, example.ofDisc.size, to, 0)

            assertEquals(example.name, example.expected.size, length)
            assertArrayEquals(example.name, example.expected, to.read(0, length))
        }
    }

    @Test
    fun `rewrites a unit in its place, and nothing around it`() {
        val before = ByteArray(7) { 1 }
        val after = ByteArray(9) { 2 }
        val buffer = direct(before + unit + after)
        val expected = examples.first().expected

        assertEquals(expected.size, DiscDolbyVision.rewrite(buffer, before.size, unit.size, buffer, before.size))

        assertArrayEquals(before + expected, buffer.read(0, before.size + expected.size))
        assertArrayEquals(after, buffer.read(before.size + unit.size, after.size))
        assertEquals(0, buffer.position())
    }

    @Test
    fun `leaves other profiles alone`() = assertEquals(OTHER_PROFILE, answerTo(examples.first().expected))

    @Test
    fun `knows other units`() {
        val others = mapOf(
            "nothing" to ByteArray(0),
            "a header alone" to unit.copyOf(2),
            "the second layer" to byteArrayOf(0x7e) + unit.drop(1),
            "without its header" to unit.copyOfRange(2, unit.size),
            "with what stands before a unit" to byteArrayOf(0, 0, 0, 1) + unit,
        )
        for ((name, other) in others) {
            assertEquals(name, UNREADABLE, answerTo(other))
        }
    }

    @Test
    fun `takes nothing that was cut or damaged on its way`() {
        for (example in examples) {
            // Zeros at the end belong to what comes after the unit.
            for (length in 0..example.ofDisc.indexOfLast { it != 0.toByte() }) {
                assertEquals("${example.name}, $length bytes", UNREADABLE, answerTo(example.ofDisc.copyOf(length)))
            }
            for (bit in 0 until example.ofDisc.size * 8) {
                assertEquals("${example.name}, bit $bit", UNREADABLE, answerTo(example.ofDisc.turned(bit)))
            }
        }
    }

    @Test
    fun `lives through nonsense with a right checksum`() {
        for (example in examples) {
            val content = example.ofDisc.content()
            for (bit in 0 until (content.size - END) * 8) {
                answerTo(content.turned(bit).sealed())
            }
            for (length in END until content.size) {
                answerTo((content.copyOf(length - END) + content.takeLast(END)).sealed())
            }
        }
    }

    @Test
    fun `stays within the buffers`() {
        val ofDisc = direct(unit)
        val room = ByteBuffer.allocateDirect(ROOM)
        val made = examples.first().expected.size
        fun rewrite(from: ByteBuffer = ofDisc, start: Int = 0, length: Int = unit.size, to: ByteBuffer = room, at: Int = 0) =
            DiscDolbyVision.rewrite(from, start, length, to, at)

        assertEquals("enough room", made, rewrite(at = ROOM - made))
        assertEquals("a byte too little", NO_ROOM, rewrite(at = ROOM - made + 1))
        assertEquals("longer than what is there", NO_ROOM, rewrite(length = unit.size + 1))
        assertEquals("longer from there on", NO_ROOM, rewrite(start = 1))
        assertEquals("begins after the end", NO_ROOM, rewrite(start = unit.size + 1, length = 0))
        assertEquals("begins before the buffer", NO_ROOM, rewrite(start = -1))
        assertEquals("shorter than nothing", NO_ROOM, rewrite(length = -1))
        assertEquals("written before the buffer", NO_ROOM, rewrite(at = -1))
        assertEquals("written after the end", NO_ROOM, rewrite(at = Int.MAX_VALUE))
        assertEquals("from memory of Java", NO_ROOM, rewrite(from = ByteBuffer.wrap(unit)))
        assertEquals("into memory of Java", NO_ROOM, rewrite(to = ByteBuffer.allocate(ROOM)))
    }
}

private fun ByteArray.turned(bit: Int) = copyOf().also { it[bit / 8] = (it[bit / 8].toInt() xor (128 shr bit % 8)).toByte() }

/** What a unit has inside: without its header, and without each 3 that keeps two zeros from looking like the beginning of a unit. */
private fun ByteArray.content() =
    drop(2).let { all -> all.filterIndexed { i, byte -> i < 2 || byte != 3.toByte() || all[i - 1] != 0.toByte() || all[i - 2] != 0.toByte() } }
        .toByteArray()

/** The unit that has this inside, with a checksum that is right. */
private fun ByteArray.sealed(): ByteArray {
    var sum = -1
    for (byte in slice(1 until size - END)) {
        sum = sum xor (byte.toInt() shl 24)
        repeat(8) { sum = (sum shl 1) xor (if (sum < 0) 0x04c11db7 else 0) }
    }
    val content = copyOf(size - END) + ByteBuffer.allocate(4).putInt(sum).array() + 0x80.toByte()
    val made = mutableListOf<Byte>(0x7c, 1)
    var zeros = 0
    for (byte in content) {
        if (zeros == 2 && byte in 0..3) {
            made += 3
            zeros = 0
        }
        made += byte
        zeros = if (byte == 0.toByte()) zeros + 1 else 0
    }
    return made.toByteArray()
}

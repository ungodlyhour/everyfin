package org.everyfin

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** More than it takes until a picture counts as missing. */
private const val MANY_LOOKS = 100

/** Not quite so many. */
private const val SOME_LOOKS = 11

class FirstSightTest {
    private val sut = FirstSight()

    private fun countMissing(looks: Int = MANY_LOOKS) = (1..looks).count { sut.isMissing() }

    @Test
    fun `waits for as long as a start takes`() {
        sut.begin()

        assertEquals(0, countMissing())
    }

    @Test
    fun `misses the picture of somebody who comes back, and says so once`() {
        sut.onPicture()
        sut.end()
        sut.begin()

        assertEquals(1, countMissing())
        assertFalse(sut.isDue)
    }

    @Test
    fun `gives it some time`() {
        sut.onPicture()
        sut.begin()

        assertEquals(0, countMissing(looks = SOME_LOOKS))
        assertTrue(sut.isMissing())
    }

    @Test
    fun `misses nothing once it is there`() {
        sut.onPicture()
        sut.begin()
        sut.onPicture()

        assertEquals(0, countMissing())
    }

    @Test
    fun `misses nothing for somebody who has left again`() {
        sut.onPicture()
        sut.begin()
        sut.end()

        assertEquals(0, countMissing())
    }

    @Test
    fun `is lost from then on, also for whoever has left and comes back`() {
        sut.onPicture()
        sut.begin()
        countMissing(looks = SOME_LOOKS)
        assertFalse(sut.isLost)

        sut.isMissing()
        sut.end()
        sut.begin()

        assertTrue(sut.isLost)
    }

    @Test
    fun `is not lost when the picture comes after all`() {
        sut.onPicture()
        sut.begin()
        countMissing()

        sut.onPicture()

        assertFalse(sut.isLost)
    }

    @Test
    fun `has a picture from when it comes until there is nothing to draw on`() {
        sut.begin()
        assertFalse(sut.isShown)

        sut.onPicture()
        assertTrue(sut.isShown)

        sut.end()
        assertFalse(sut.isShown)
    }

    @Test
    fun `has no picture when the news of it comes too late`() {
        sut.begin()
        sut.end()
        sut.onPicture()

        assertFalse(sut.isShown)
    }

    @Test
    fun `gives each visit its own time`() {
        sut.onPicture()
        sut.begin()
        countMissing(looks = SOME_LOOKS)
        sut.end()
        sut.begin()

        assertEquals(0, countMissing(looks = SOME_LOOKS))
    }
}

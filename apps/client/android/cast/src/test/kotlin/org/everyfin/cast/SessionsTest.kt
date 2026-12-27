package org.everyfin.cast

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class SessionsTest {
    /** The one that Google has, if any, and what it was told to do. */
    private var open: String? = null
    private val done = mutableListOf<String>()
    private val told = mutableListOf<String>()

    /** What is to happen, and when. */
    private val plans = mutableListOf<Pair<Long, () -> Unit>>()
    private var now = 0L
    private val sut = Sessions<String>(
        isFree = { open == null },
        end = { withPage -> done += if (withPage) "end with the page" else "end" },
        later = { delay, work -> plans += now + delay to work },
        tell = { told += it },
    )

    private fun pass(time: Long) {
        now += time
        plans.filter { it.first <= now }.also { plans -= it.toSet() }.forEach { it.second() }
    }

    /** Hears what comes of it as `there`, `new` or `no`. */
    private fun want(id: String, answers: MutableList<String> = done) = sut.want(
        id,
        limitMs = 10_000,
        reach = { done += "go to $id" },
        giveUp = { done += "give up" },
    ) { answers += mapOf(true to "there", false to "new", null to "no").getValue(it) }

    private fun start(id: String, wasThere: Boolean = true) {
        open = id
        sut.onStarted(id, id, wasThere)
    }

    private fun end(change: String = "cleared") {
        val session = open!!
        sut.onEnded(session, change)
        open = null
        pass(0)
    }

    @Test
    fun `the one that was asked for says how the device is until it is over`() {
        want("den")
        start("den", wasThere = false)
        sut.onSuspended("den")
        sut.onResumed("den")
        end("lost")

        assertEquals(listOf("go to den", "new"), done)
        assertEquals(listOf("away", "back", "lost"), told)
        assertNull(sut.current)
    }

    @Test
    fun `one that Google begins by itself is ended, and the page of somebody else stays`() {
        start("den")

        assertEquals(listOf("end"), done)
        assertNull(sut.current)
    }

    @Test
    fun `one that comes too late takes its page along again`() {
        want("den")
        pass(10_000)
        start("den", wasThere = false)

        assertEquals(listOf("go to den", "give up", "no", "end with the page"), done)
        assertNull(sut.current)
    }

    @Test
    fun `the next one waits until the last is over`() {
        want("den")
        start("den")
        want("kitchen")
        assertEquals(listOf("go to den", "there", "end"), done)

        end()
        start("kitchen")

        assertEquals(listOf("go to den", "there", "end", "go to kitchen", "there"), done)
        assertEquals("kitchen", sut.current)
        assertEquals(emptyList<String>(), told)
    }

    @Test
    fun `only the last wish counts`() {
        val first = mutableListOf<String>()
        want("den", first)
        want("kitchen")
        sut.onStarted("den", "den", false)

        assertEquals(listOf("no"), first)
        assertEquals("end with the page", done.last())
    }

    @Test
    fun `a device that refuses is said at once`() {
        want("den")
        sut.onStartFailed()
        pass(10_000)

        assertEquals(listOf("go to den", "no"), done)
    }

    @Test
    fun `stopping is done once Google says so`() {
        want("den")
        start("den")
        sut.stop { done += "stopped $it" }
        assertEquals("end with the page", done.last())

        end()

        assertEquals("stopped true", done.last())
        assertEquals(emptyList<String>(), told)
    }

    @Test
    fun `leaving is no news, and nothing where nobody is`() {
        sut.leave()
        want("den")
        start("den")
        sut.leave()
        end()

        assertEquals(listOf("go to den", "there", "end"), done)
        assertEquals(emptyList<String>(), told)
    }

    @Test
    fun `leaving on the way has Google give up, and ends what comes after all`() {
        want("den")
        sut.leave()
        assertEquals(listOf("go to den", "give up", "no"), done)
        pass(10_000)
        start("den", wasThere = false)

        assertEquals(listOf("go to den", "give up", "no", "end with the page"), done)
        assertNull(sut.current)
    }
}

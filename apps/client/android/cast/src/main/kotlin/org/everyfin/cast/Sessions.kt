package org.everyfin.cast

/**
 * Keeps the session that was asked for apart from all others. Google calls a line to one device a session [S], and has one at a
 * time. It ends slowly, may begin when nobody waits for it any more, and always comes with our page. So one that nobody has asked
 * for is ended, with the page if that has come along.
 */
class Sessions<S : Any>(
    private val isFree: () -> Boolean,
    private val end: (withPage: Boolean) -> Unit,
    private val later: (delayMs: Long, work: () -> Unit) -> Unit,
    /** Hears what becomes of the [current] one, by the words of `CastChange` in Dart. */
    private val tell: (change: String) -> Unit,
) {
    private var wish: Wish? = null

    /** What waits until the last one is over. */
    private val afterwards = mutableListOf<() -> Unit>()

    /** The one that was asked for, and that nobody has let go of. */
    var current: S? = null
        private set

    /**
     * Has [reach] go to the device with this [id] once no other session is left, and calls [done] with whether our page was there
     * before, or with null when that does not work. After [limitMs] that is so as well, and [giveUp] is called.
     */
    fun want(id: String, limitMs: Long, reach: () -> Unit, giveUp: () -> Unit, done: (wasThere: Boolean?) -> Unit) {
        close()
        val wish = Wish(id, giveUp, done).also { this.wish = it }
        later(limitMs) {
            if (this.wish === wish) {
                cancel()
            }
        }
        whenFree {
            if (this.wish === wish) {
                reach()
            }
        }
    }

    /** The one that was asked for may come all the same, and is ended then. */
    private fun cancel() {
        wish?.giveUp?.invoke()
        close()
    }

    private fun close(wasThere: Boolean? = null) {
        val done = wish?.done
        wish = null
        done?.invoke(wasThere)
    }

    private fun whenFree(work: () -> Unit) {
        if (isFree()) {
            return work()
        }

        afterwards += work
        current = null
        end(false)
    }

    /** Ends the current one and our page with whatever that has on. */
    fun stop(done: (Boolean) -> Unit) {
        if (current == null) {
            return done(false)
        }

        current = null
        afterwards += { done(true) }
        end(true)
    }

    /** Lets go of the device, and of the way to it. What plays there plays on. */
    fun leave() {
        cancel()
        if (current != null) {
            current = null
            end(false)
        }
    }

    fun onStarted(session: S, id: String?, wasThere: Boolean) {
        if (wish == null || wish?.id != id) {
            return end(!wasThere)
        }

        current = session
        close(wasThere)
    }

    fun onStartFailed() = close()

    fun onSuspended(session: S) = tellOf(session, "away")

    fun onResumed(session: S) = tellOf(session, "back")

    /** Google's code forgets it only after this. */
    fun onEnded(session: S, change: String) {
        tellOf(session, change)
        if (session === current) {
            current = null
        }
        later(0) { afterwards.toList().also { afterwards.clear() }.forEach { it() } }
    }

    private fun tellOf(session: S, change: String) {
        if (session === current) {
            tell(change)
        }
    }

    private class Wish(val id: String, val giveUp: () -> Unit, val done: (Boolean?) -> Unit)
}

package org.everyfin

private const val HEADER_BYTES = 2

/** In a unit, a 3 follows two zeros that would otherwise look like the beginning of the next. It belongs to nothing. */
private const val APART = 3

/** Whoever makes something up may put it into a message of the first kind, and into the second once it is registered. */
private const val UNREGISTERED = 5
private const val REGISTERED = 4

/** The country, the maker, and what of theirs it is. */
private val HDR10_PLUS = byteArrayOf(0xB5.toByte(), 0, 0x3C, 0, 1, 4)

/** Reads the messages of a [unit] that has [length] bytes. */
private class Messages(private val unit: ByteArray, length: Int) {
    /** A 1 with nothing but zeros after it closes the unit. */
    private val end = (length - 1 downTo HEADER_BYTES).firstOrNull { unit[it].toInt() != 0 } ?: 0
    private var zeros = 0
    var at = HEADER_BYTES
        private set
    val hasMore get() = at < end

    private fun read(): Int {
        if (zeros == 2 && hasMore && unit[at].toInt() == APART) {
            at++
            zeros = 0
        }
        if (!hasMore) {
            return 0
        }

        return (unit[at++].toInt() and 0xFF).also { zeros = if (it == 0) minOf(zeros + 1, 2) else 0 }
    }

    /** Each 255 stands for itself and says that more follows. */
    fun readNumber(): Int {
        var sum = 0
        do {
            val byte = read()
            sum += byte
        } while (byte == 0xFF)
        return sum
    }

    fun skip(bytes: Int) {
        var left = bytes
        while (left > 0 && hasMore) {
            read()
            left--
        }
    }
}

/** Calls [onMessage] for each message of a [unit] with where its kind stands, and whether it is HDR10+. */
private inline fun readMessages(unit: ByteArray, length: Int, onMessage: (kindAt: Int, isHdr10Plus: Boolean) -> Unit) {
    val messages = Messages(unit, length)
    while (messages.hasMore) {
        val kindAt = messages.at
        val kind = messages.readNumber()
        val size = messages.readNumber()
        val begin = messages.at
        messages.skip(size)
        onMessage(kindAt, kind == REGISTERED && HDR10_PLUS.indices.all { unit.getOrNull(begin + it) == HDR10_PLUS[it] })
    }
}

fun hasHdr10Plus(unit: ByteArray, length: Int): Boolean {
    var isFound = false
    readMessages(unit, length) { _, isHdr10Plus -> isFound = isFound || isHdr10Plus }
    return isFound
}

/**
 * Some chips show nothing at all, or everything in purple, when a film has both Dolby Vision and HDR10+:
 * https://github.com/androidx/media/issues/1895. A decoder for Dolby Vision has no use for the latter. So where other messages
 * share a [unit] with it, it becomes one that everybody passes over. Says whether there are any others.
 */
fun hideHdr10Plus(unit: ByteArray, length: Int): Boolean {
    var isHidden = false
    var hasOthers = false
    readMessages(unit, length) { kindAt, isHdr10Plus ->
        if (isHdr10Plus) {
            unit[kindAt] = UNREGISTERED.toByte()
            isHidden = true
        } else {
            hasOthers = true
        }
    }
    return hasOthers || !isHidden
}

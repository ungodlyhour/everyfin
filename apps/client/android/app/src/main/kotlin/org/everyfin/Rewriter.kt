package org.everyfin

import androidx.annotation.OptIn
import androidx.media3.common.util.ParsableByteArray
import androidx.media3.common.util.UnstableApi
import java.nio.ByteBuffer

/** What Dolby says about a picture takes a few hundred bytes, and what else is changed no more than some thousand. */
const val LARGEST_UNIT = 32 shl 10

/** Rewrites one unit after the other, see [DiscDolbyVision]. For one thread. */
@OptIn(UnstableApi::class)
class Rewriter {
    private val room = ByteBuffer.allocateDirect(LARGEST_UNIT)

    /** What came out last, for a picture that has nothing of its own. Without any content before the first. */
    val last = ParsableByteArray(ByteArray(LARGEST_UNIT), 0)

    /** One that cannot be read changes nothing. None may be longer than [LARGEST_UNIT]. */
    fun rewrite(unit: ParsableByteArray) {
        val size = unit.limit()
        room.clear()
        room.put(unit.data, 0, size)
        val made = when (val answer = DiscDolbyVision.rewrite(room, 0, size, room, 0)) {
            // Somebody has rewritten it before, and the file does not say so.
            DiscDolbyVision.OTHER_PROFILE -> size
            else -> answer
        }
        if (made > 0) {
            room.clear()
            room.get(last.data, 0, made)
            last.setLimit(made)
        }
    }
}

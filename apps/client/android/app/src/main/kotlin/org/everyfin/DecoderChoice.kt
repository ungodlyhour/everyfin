package org.everyfin

import android.content.SharedPreferences
import android.os.Build
import androidx.annotation.OptIn
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.mediacodec.MediaCodecInfo
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector
import java.util.concurrent.ConcurrentHashMap

/** Whether it was asked for because of Dolby Vision. The chip itself can call that something else. */
@get:OptIn(UnstableApi::class)
val MediaCodecInfo.isForDolbyVision get() = mimeType == MimeTypes.VIDEO_DOLBY_VISION

/**
 * Decoders of this device that take a film in Dolby Vision, show nothing of it and do not complain. Whoever watches has to
 * wait until that is noticed, so it is found out once, and again when the device has got another version of its system.
 */
@OptIn(UnstableApi::class)
class BlindDecoders(private val kept: SharedPreferences) {
    var onFound: () -> Unit = {}

    private val names get() = kept.getStringSet(Build.FINGERPRINT, null).orEmpty()

    /** Some chips have one decoder for everything, and it is only blind for this. */
    operator fun contains(decoder: MediaCodecInfo) = decoder.isForDolbyVision && decoder.name in names

    /** A decoder that shows nothing of a film in two [layers] may still show every other one. */
    fun has(decoder: MediaCodecInfo, layers: Layers) = decoder.name + layers.mark in names

    /** Any other video can also be at fault itself. But for this one, devices are known to name decoders that never work. */
    fun add(decoder: MediaCodecInfo, layers: Layers?) {
        if (decoder.isForDolbyVision) {
            val all = names + (decoder.name + layers?.mark.orEmpty())
            kept.edit().clear().putStringSet(Build.FINGERPRINT, all).apply()
            onFound()
        }
    }
}

/** One of the decoders of this device, asked for one video. It [claims] to play that in time when Android says so. */
@OptIn(UnstableApi::class)
class Asked(val decoder: MediaCodecInfo, claims: () -> Boolean) {
    val claims by lazy(claims)
}

/**
 * When a decoder cannot be opened, Media3 goes on to the next at once. That is right for as long as it helps. But a program that
 * takes over from the chip has to keep up with the film, or somebody waits for a picture that never comes. And as long as
 * [mayWait] says that the chip is worth another try, none takes over at all. Once one does, it is noted that the [chip] has failed.
 */
@OptIn(UnstableApi::class)
class ChipFirst(private val chip: Chip, private val mayWait: (chip: Asked, fault: Exception) -> Boolean) {
    /** The first of the chip to fail and why, which is also what Media3 says in the end. */
    @Volatile
    private var failed: Pair<Asked, Exception>? = null

    @Volatile
    private var last: Asked? = null

    /** Whether a decoder has been asked and did not answer yet. Media3 stands still for that time. */
    @Volatile
    var isOpening = false
        private set

    /** How many decoders have been opened or have refused. */
    @Volatile
    var answers = 0
        private set

    /** Who is at fault when there is no picture: the one that does not answer, or else the first that failed. */
    val failing get() = last.takeIf { isOpening } ?: failed?.first ?: last

    fun <T> open(next: Asked, make: () -> T): T {
        failed?.let { (first, fault) ->
            // Asked first, because what is worth waiting for now has to be that a moment later as well.
            if (!next.decoder.hardwareAccelerated && (mayWait(first, fault) || !next.claims)) {
                throw fault
            }
        }

        last = next
        isOpening = true
        try {
            return make().also {
                failed?.let { (first, fault) ->
                    if (!next.decoder.hardwareAccelerated && !isTaken(fault)) {
                        chip.onFailed(first.decoder)
                    }
                }
                failed = null
            }
        } catch (error: Exception) {
            giveUp(error)
            throw error
        } finally {
            // Counted first, so that whoever sees that none opens any more knows of the answer.
            answers++
            isOpening = false
        }
    }

    /** Also for what Media3 knows nothing of, such as that no picture came. */
    fun giveUp(error: Exception) {
        last?.takeIf { it.decoder.hardwareAccelerated }?.let { failed = failed ?: (it to error) }
    }
}

/** The decoders of this device for one video, without those that have failed. */
@OptIn(UnstableApi::class)
class DecoderChoice(
    private val blind: BlindDecoders,
    private val all: MediaCodecSelector = MediaCodecSelector.DEFAULT,
) : MediaCodecSelector {
    private val failed: MutableSet<Pair<String, String>> = ConcurrentHashMap.newKeySet()

    /** Whether any decoder is left out because it failed with this video. */
    val isReduced get() = failed.isNotEmpty()

    /** Returns false when it was left out already. */
    fun exclude(decoder: MediaCodecInfo) = failed.add(decoder.name to decoder.mimeType)

    /**
     * What becomes of a [film] in two layers: a decoder gets it that says of itself that it [plays] the film like that. Those for
     * Dolby Vision are of use only where the screen shows that, and make ordinary colours elsewhere.
     */
    fun chooseLayers(film: Format, canRewrite: () -> Boolean, plays: (MediaCodecInfo, Format) -> Boolean): Layers {
        val decoders = getDecoderInfos(MimeTypes.VIDEO_DOLBY_VISION, isSecure = false, isTunneled = false)
        fun hasFor(layers: Layers) = film.showing(layers).let { shown -> decoders.any { it.isFor(shown, layers, plays) } }
        return when {
            hasFor(Layers.BOTH) -> Layers.BOTH
            hasFor(Layers.REWRITTEN) && canRewrite() -> Layers.REWRITTEN
            else -> Layers.FIRST
        }
    }

    /**
     * What is left of the [decoders] that Media3 would try one after the other for this [film]. It looks at the kind of Dolby
     * Vision only to put them in order. So it can begin with one that is too weak, and when the right one does not open it goes
     * on to one for another kind, which shows this one in wrong colours and does not complain, or to one for HEVC, which would get
     * the film without its HDR10+. None of that is needed where [FirstLayer] takes over.
     */
    fun reduce(decoders: List<MediaCodecInfo>, film: Format, plays: (MediaCodecInfo, Format) -> Boolean) =
        when (val layers = film.layers) {
            Layers.BOTH, Layers.REWRITTEN -> decoders.filter { it.isForDolbyVision && it.isFor(film, layers, plays) }
            else -> decoders
        }

    /** One that showed nothing of such a film before is for none. */
    private fun MediaCodecInfo.isFor(film: Format, layers: Layers, plays: (MediaCodecInfo, Format) -> Boolean) =
        plays(this, film) && !blind.has(this, layers)

    override fun getDecoderInfos(type: String, isSecure: Boolean, isTunneled: Boolean) =
        all.getDecoderInfos(type, isSecure, isTunneled).filter { it.name to it.mimeType !in failed && it !in blind }
}

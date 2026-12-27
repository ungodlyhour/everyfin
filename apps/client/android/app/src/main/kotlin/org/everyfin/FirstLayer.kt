package org.everyfin

import android.net.Uri
import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.ColorInfo
import androidx.media3.common.DataReader
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.ParserException
import androidx.media3.common.util.ParsableByteArray
import androidx.media3.common.util.UnstableApi
import androidx.media3.container.NalUnitUtil
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.ExtractorsFactory
import androidx.media3.extractor.TrackOutput
import java.io.EOFException

/**
 * What Dolby says about a picture, such as how to put the layers together, and the second layer. HEVC gives these kinds of unit no
 * meaning, and every other decoder has to pass over them.
 */
private const val ABOUT_PICTURE = 62
private const val SECOND_LAYER = 63

/** One that holds messages, such as HDR10+, and those that close a film. */
private const val MESSAGES = 39
private val ENDS = 36..37

/** Media3 has this before every unit, in place of the length that the file has there, and hands it on by itself. */
private const val UNIT_BEGINS = 1
private const val BEGINNING_BYTES = 4

/** Room for a large picture in 4K. It grows for one that takes more. */
private const val LARGE_PICTURE = 4 shl 20

private const val TWO_LAYERS = "dvhe.07"
private const val ONE_LAYER = "dvhe.08"

/** What becomes of a film in two layers. The [mark] tells apart what a decoder failed with. */
enum class Layers(val mark: String = "") {
    /** A decoder for two puts them together. */
    BOTH(" with two layers"),

    /** A decoder for one gets the first, and beside it what Dolby says about each picture, rewritten for that one alone. */
    REWRITTEN(" with a rewritten layer"),

    /** Any decoder for HEVC with 10 bits gets the first, which is a whole film in HDR10. */
    FIRST,

    /** The same, because the file only says that it has a second one. */
    MISSING,

    /** The first picture has yet to show which of these it is. */
    UNDECIDED,
}

/** Dolby Vision 7, as discs have it: a whole film in HDR10, and a second layer that adds to it. */
@get:OptIn(UnstableApi::class)
val Format.hasTwoLayers get() = sampleMimeType == MimeTypes.VIDEO_DOLBY_VISION && codecs.orEmpty().startsWith(TWO_LAYERS)

/** What has become of the two layers of this film. Null for a film that never had two. In a list, nobody has touched them. */
@get:OptIn(UnstableApi::class)
val Format.layers get() = customData as? Layers ?: Layers.BOTH.takeIf { hasTwoLayers }

/** This film in two [layers] as a decoder gets it. */
@OptIn(UnstableApi::class)
fun Format.showing(layers: Layers): Format {
    val film = buildUpon().setCustomData(layers)
    return when (layers) {
        Layers.BOTH, Layers.UNDECIDED -> film
        Layers.REWRITTEN -> film.setCodecs(codecs?.replaceFirst(TWO_LAYERS, ONE_LAYER)).setColorInfo(findColours())
        Layers.FIRST, Layers.MISSING -> film.setSampleMimeType(MimeTypes.VIDEO_H265)
            .setCodecs(NalUnitUtil.getH265BaseLayerCodecsString(initializationData))
            .setColorInfo(findColours())
    }.build()
}

/** What the picture or the file says of them. Where neither says anything it still is HDR10, because the first layer always is. */
@OptIn(UnstableApi::class)
private fun Format.findColours() = colorInfo?.takeIf { it.colorTransfer != Format.NO_VALUE }
    ?: (colorInfo?.buildUpon() ?: ColorInfo.Builder())
        .setColorSpace(C.COLOR_SPACE_BT2020)
        .setColorRange(C.COLOR_RANGE_LIMITED)
        .setColorTransfer(C.COLOR_TRANSFER_ST2084)
        .build()

/**
 * Plays films in Dolby Vision 7 from their first layer, unless this device [chooses][choose] both. Media3 finds no decoder for
 * them before version 1.12, and plays the sound alone or takes a decoder for another kind of Dolby Vision, which shows them in
 * grey: https://github.com/androidx/media/issues/3486
 *
 * Many files only say that they have two, because somebody has made the picture anew and kept what the file said of it.
 * Whether that is true shows with the first picture, so a decoder for Dolby Vision waits for that one, see [Renderers]. Nothing
 * else does. Otherwise a film that goes on in its middle would first have to fetch the picture that it begins with.
 */
@OptIn(UnstableApi::class)
class FirstLayer(private val choose: (Format) -> Layers) {
    /** Whether more than the first layer is worth another try. The thread that reads the file asks. */
    @Volatile
    private var mayGiveMore = true

    @Volatile
    private var hasGivenMore = false

    /**
     * From the next time on that the file is read, the first layer plays alone. Returns false where that is nothing new, so that
     * nobody tries the same again without end: where it did already, and in a list, whose pieces do not come through here.
     */
    fun takeOver(): Boolean {
        val isNew = mayGiveMore && hasGivenMore
        mayGiveMore = false
        return isNew
    }

    /** Has everything that [files] find come through here. */
    fun outOf(files: ExtractorsFactory) = object : ExtractorsFactory {
        override fun createExtractors() = files.createExtractors().map(::outOf).toTypedArray()

        override fun createExtractors(uri: Uri, headers: Map<String, List<String>>) =
            files.createExtractors(uri, headers).map(::outOf).toTypedArray()
    }

    fun outOf(extractor: Extractor): Extractor = Sorted(extractor)

    private inner class Sorted(private val inner: Extractor) : Extractor by inner {
        private val pictures = mutableMapOf<Int, Pictures>()

        override fun getSniffFailureDetails() = inner.sniffFailureDetails

        override fun init(output: ExtractorOutput) {
            pictures.clear()
            inner.init(object : ExtractorOutput by output {
                override fun track(id: Int, type: Int): TrackOutput {
                    val track = output.track(id, type)
                    if (type != C.TRACK_TYPE_VIDEO) {
                        return track
                    }

                    return pictures.getOrPut(id) { Pictures(track, isFirst = pictures.isEmpty()) }
                }
            })
        }

        override fun seek(position: Long, timeUs: Long) {
            pictures.values.forEach(Pictures::begin)
            inner.seek(position, timeUs)
        }

        override fun getUnderlyingImplementation(): Extractor = inner.underlyingImplementation
    }

    /**
     * Messages with HDR10+ in the first picture, and what comes [behind] them. A decoder for HDR10 gets them and one for Dolby
     * Vision does not, and which of the two it is shows at the end of that picture.
     */
    private class Waiting(val messages: ParsableByteArray) {
        val behind = ParsableByteArray(ByteArray(LARGE_PICTURE), 0)
    }

    /** What happens to the unit that comes in now. */
    private enum class Now { NOT_KNOWN, PASSED_ON, LEFT_OUT, HELD }

    /**
     * Looks at the first byte of each unit and at little else, as there can be 12 MB a second and little to read them with. Only
     * the few that are changed are held until they are whole, and those are small.
     */
    private inner class Pictures(private val track: TrackOutput, private val isFirst: Boolean) : TrackOutput {
        private val beginning = ParsableByteArray(byteArrayOf(0, 0, 0, UNIT_BEGINS.toByte()))
        private val read = ParsableByteArray(8 shl 10)
        private val held = ParsableByteArray(ByteArray(LARGEST_UNIT), 0)
        private val rewriter by lazy(LazyThreadSafetyMode.NONE, ::Rewriter)

        /** Null for every other video. */
        private var layers: Layers? = null

        /** Whether a decoder gets something else than the file has. */
        private val isChanged get() = layers != null && layers != Layers.BOTH

        /** For as long as nobody knows whether its two layers are there. */
        private var undecided: Format? = null
        private val waiting = mutableListOf<Waiting>()

        // Of the picture that comes in now.
        private var now = Now.PASSED_ON
        private var kind = 0
        private var hasSecond = false
        private var hasExplanation = false
        private var isExplained = false
        private var missing = 0

        /** What has come of a picture so far belongs to none. */
        fun begin() {
            now = Now.PASSED_ON
            held.reset(0)
            waiting.clear()
            hasSecond = false
            hasExplanation = false
            isExplained = false
            missing = 0
        }

        override fun durationUs(durationUs: Long) = track.durationUs(durationUs)

        override fun format(format: Format) {
            val chosen = when {
                !format.hasTwoLayers -> null
                isFirst && mayGiveMore -> choose(format)
                // Some files have the second layer in a track of its own. That one alone is no film.
                else -> Layers.FIRST
            }
            layers = chosen
            undecided = format.takeIf { chosen == Layers.BOTH || chosen == Layers.REWRITTEN }
            track.format(
                when {
                    chosen == null -> format
                    undecided == null -> format.showing(chosen)
                    else -> format.showing(chosen).showing(Layers.UNDECIDED)
                },
            )
        }

        override fun sampleData(input: DataReader, length: Int, mayEnd: Boolean, part: Int): Int {
            if (now == Now.PASSED_ON && waiting.isEmpty()) {
                return track.sampleData(input, length, mayEnd, part)
            }

            val most = if (now == Now.NOT_KNOWN) 1 else read.capacity()
            val size = input.read(read.data, 0, minOf(length, most))
            if (size == C.RESULT_END_OF_INPUT && !mayEnd) {
                throw EOFException()
            }

            if (size > 0) {
                read.position = 0
                sampleData(read, size, part)
            }
            return size
        }

        /**
         * What Matroska has beside a picture comes apart from it, behind the size that the picture had. No decoder for HEVC is
         * given any of it, so it goes along with the second layer.
         */
        override fun sampleData(data: ParsableByteArray, length: Int, part: Int) {
            if (isChanged && part == TrackOutput.SAMPLE_DATA_PART_SUPPLEMENTAL) {
                data.skipBytes(length)
                missing += length
                return
            }

            if (layers != null && length == BEGINNING_BYTES && data.peekInt() == UNIT_BEGINS) {
                finish()
                now = Now.NOT_KNOWN
                return data.skipBytes(length)
            }

            if (now == Now.NOT_KNOWN && length > 0) {
                sort(data.peekUnsignedByte() shr 1 and 0x3F, part)
            }
            if (now == Now.HELD && held.limit() + length > LARGEST_UNIT) {
                letGo()
            }
            when (now) {
                Now.LEFT_OUT -> data.skipBytes(length)
                Now.HELD -> held.add(data, length)
                else -> return pass(data, length, part)
            }
            missing += length
        }

        private fun sort(kind: Int, part: Int) {
            this.kind = kind
            hasSecond = hasSecond || kind == SECOND_LAYER
            hasExplanation = hasExplanation || kind == ABOUT_PICTURE
            now = when {
                !isChanged -> Now.PASSED_ON
                kind == SECOND_LAYER -> Now.LEFT_OUT
                kind == ABOUT_PICTURE -> if (layers == Layers.REWRITTEN) Now.HELD else Now.LEFT_OUT
                kind == MESSAGES && layers == Layers.REWRITTEN -> Now.HELD
                else -> Now.PASSED_ON
            }
            if (now != Now.PASSED_ON) {
                missing += BEGINNING_BYTES
                return
            }

            if (kind in ENDS) {
                explain()
            }
            passBeginning(part)
        }

        private fun pass(data: ParsableByteArray, length: Int, part: Int = TrackOutput.SAMPLE_DATA_PART_MAIN) {
            val last = waiting.lastOrNull() ?: return track.sampleData(data, length, part)
            last.behind.add(data, length)
        }

        private fun passBeginning(part: Int = TrackOutput.SAMPLE_DATA_PART_MAIN) {
            beginning.position = 0
            pass(beginning, BEGINNING_BYTES, part)
        }

        /** Nothing that has to be changed is as long as this, so it is damaged, or something else. */
        private fun letGo() {
            if (kind == MESSAGES) {
                give(held)
                now = Now.PASSED_ON
            } else {
                now = Now.LEFT_OUT
            }
            held.reset(0)
        }

        /** The unit that came in is whole. */
        private fun finish() {
            // One with nothing after its beginning is of no kind.
            if (now == Now.NOT_KNOWN) {
                missing += BEGINNING_BYTES
            } else if (now == Now.HELD && kind == ABOUT_PICTURE) {
                rewriter.rewrite(held)
            } else if (now == Now.HELD && undecided != null && hasHdr10Plus(held.data, held.limit())) {
                waiting += Waiting(ParsableByteArray(held.data.copyOf(held.limit())))
            } else if (now == Now.HELD) {
                giveMessages(held)
            }
            held.reset(0)
            now = Now.PASSED_ON
        }

        private fun giveMessages(unit: ParsableByteArray) {
            if (layers != Layers.REWRITTEN || hideHdr10Plus(unit.data, unit.limit())) {
                give(unit)
            }
        }

        private fun give(unit: ParsableByteArray) {
            passBeginning()
            unit.position = 0
            pass(unit, unit.limit())
            missing -= BEGINNING_BYTES + unit.limit()
        }

        /**
         * Has what Dolby says about the picture behind everything else, as some decoders show nothing otherwise:
         * https://github.com/xbmc/xbmc/pull/31168. Nobody knows what they do without any. So where it is missing or damaged, it is
         * that of the picture before, even from before a jump.
         */
        private fun explain() {
            if (layers == Layers.REWRITTEN && !isExplained && rewriter.last.limit() > 0) {
                isExplained = true
                give(rewriter.last)
            }
        }

        override fun sampleMetadata(timeUs: Long, flags: Int, size: Int, offset: Int, crypto: TrackOutput.CryptoData?) {
            // Nobody makes files with several pictures in one block. The server can have those.
            if (isChanged && offset > 0) {
                throw ParserException.createForUnsupportedContainerFeature("Two layers in blocks of several pictures")
            }

            finish()
            val kept = if (isChanged) flags and C.BUFFER_FLAG_HAS_SUPPLEMENTAL_DATA.inv() else flags
            if (size > missing) {
                explain()
            }
            undecided?.let(::decide)
            undecided = null
            val left = size - missing
            begin()
            if (left > 0) {
                track.sampleMetadata(timeUs, kept, left, offset, crypto)
            }
        }

        private fun decide(film: Format) {
            val isAsChosen = if (layers == Layers.BOTH) hasSecond else isExplained
            val found = layers?.takeIf { isAsChosen } ?: if (hasSecond || hasExplanation) Layers.FIRST else Layers.MISSING
            layers = found
            hasGivenMore = isAsChosen
            track.format(film.showing(found))
            val all = waiting.toList()
            waiting.clear()
            for (part in all) {
                giveMessages(part.messages)
                pass(part.behind, part.behind.limit())
            }
        }
    }
}

@OptIn(UnstableApi::class)
private fun ParsableByteArray.add(data: ParsableByteArray, length: Int) {
    val size = limit()
    if (size + length > capacity()) {
        ensureCapacity(maxOf(size + length, 2 * capacity()))
    }
    setLimit(size + length)
    data.readBytes(this.data, size, length)
}

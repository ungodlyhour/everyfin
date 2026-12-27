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
 * What tells a decoder for Dolby Vision how to put the layers together, and the second layer. HEVC gives these kinds of unit no
 * meaning, and every other decoder has to pass over them.
 */
private const val HOW_TO_JOIN = 62
private const val SECOND_LAYER = 63

/** Media3 has this before every unit, in place of the length that the file has there, and hands it on by itself. */
private const val UNIT_BEGINS = 1
private const val BEGINNING_BYTES = 4

/** Dolby Vision 7, as discs have it: a whole film in HDR10, and a second layer that adds to it. */
@get:OptIn(UnstableApi::class)
val Format.hasTwoLayers get() = sampleMimeType == MimeTypes.VIDEO_DOLBY_VISION && codecs.orEmpty().startsWith("dvhe.07")

/**
 * The film in HDR10 by itself, for any decoder that knows HEVC with 10 bits. What the picture or the file says of its colours
 * stays. Where neither says anything it still is HDR10, because the first layer always is.
 */
@OptIn(UnstableApi::class)
fun Format.toFirstLayer(): Format {
    val colours = colorInfo?.takeIf { it.colorTransfer != Format.NO_VALUE }
        ?: (colorInfo?.buildUpon() ?: ColorInfo.Builder())
            .setColorSpace(C.COLOR_SPACE_BT2020)
            .setColorRange(C.COLOR_RANGE_LIMITED)
            .setColorTransfer(C.COLOR_TRANSFER_ST2084)
            .build()
    return buildUpon()
        .setSampleMimeType(MimeTypes.VIDEO_H265)
        .setCodecs(NalUnitUtil.getH265BaseLayerCodecsString(initializationData))
        .setColorInfo(colours)
        .build()
}

/**
 * Plays films in Dolby Vision 7 from their first layer, where no decoder [plays both][isBothPlayed]. Media3 finds none for them
 * before version 1.12, and plays the sound alone or takes a decoder for another kind of Dolby Vision, which shows them in grey:
 * https://github.com/androidx/media/issues/3486
 *
 * Many files only say that they have two, because somebody has made the picture anew and kept what the file said of it.
 * Whether that is true shows with the first picture, so a decoder for both waits for that one.
 */
@OptIn(UnstableApi::class)
class FirstLayer(private val isBothPlayed: (Format) -> Boolean) {
    /** Whether the second layer is worth another try. The thread that reads the file asks. */
    @Volatile
    private var mayPlayBoth = true

    @Volatile
    private var hasGivenBoth = false

    /**
     * From the next time on that the file is read, the first layer plays alone. Returns false where that is nothing new, so that
     * nobody tries the same again without end: where it did already, and in a list, whose pieces do not come through here.
     */
    fun takeOver(): Boolean {
        val isNew = mayPlayBoth && hasGivenBoth
        mayPlayBoth = false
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
                    return if (type == C.TRACK_TYPE_VIDEO) pictures.getOrPut(id) { Pictures(track) } else track
                }
            })
        }

        override fun seek(position: Long, timeUs: Long) {
            pictures.values.forEach(Pictures::begin)
            inner.seek(position, timeUs)
        }

        override fun getUnderlyingImplementation(): Extractor = inner.underlyingImplementation
    }

    /** Looks at the first byte of each unit and at nothing else, as there can be 12 MB a second and little to read them with. */
    private inner class Pictures(private val track: TrackOutput) : TrackOutput {
        private val beginning = ParsableByteArray(byteArrayOf(0, 0, 0, UNIT_BEGINS.toByte()))
        private val first = ParsableByteArray(1)
        private val dropped = ByteArray(8 shl 10)

        /** With two layers, for as long as nobody knows whether they are there. */
        private var undecided: Format? = null
        private var isSorted = false
        private var isCut = false

        // Of the picture that comes in now.
        private var isAtBeginning = false
        private var isLeftOut = false
        private var isBoth = false
        private var missing = 0

        /** What has come of a picture so far belongs to none. */
        fun begin() {
            isAtBeginning = false
            isLeftOut = false
            isBoth = false
            missing = 0
        }

        override fun durationUs(durationUs: Long) = track.durationUs(durationUs)

        override fun format(format: Format) {
            isSorted = format.hasTwoLayers
            isCut = isSorted && !(mayPlayBoth && isBothPlayed(format))
            undecided = format.takeIf { isSorted && !isCut }
            if (undecided == null) {
                track.format(if (isCut) format.toFirstLayer() else format)
            }
        }

        override fun sampleData(input: DataReader, length: Int, mayEnd: Boolean, part: Int): Int {
            if (!isAtBeginning && !isLeftOut) {
                return track.sampleData(input, length, mayEnd, part)
            }

            val into = if (isAtBeginning) first.data else dropped
            val read = input.read(into, 0, minOf(length, into.size))
            if (read == C.RESULT_END_OF_INPUT && !mayEnd) {
                throw EOFException()
            }

            if (isAtBeginning && read > 0) {
                first.position = 0
                sampleData(first, read, part)
            } else if (read > 0) {
                missing += read
            }
            return read
        }

        /**
         * What Matroska has beside a picture comes apart from it, behind the size that the picture had. No decoder for HEVC is
         * given any of it, so it goes along with the second layer.
         */
        override fun sampleData(data: ParsableByteArray, length: Int, part: Int) {
            if (isCut && part == TrackOutput.SAMPLE_DATA_PART_SUPPLEMENTAL) {
                data.skipBytes(length)
                missing += length
                return
            }

            if (isSorted && length == BEGINNING_BYTES && data.peekInt() == UNIT_BEGINS) {
                dropEmpty()
                isAtBeginning = true
                return data.skipBytes(length)
            }

            if (isAtBeginning && length > 0) {
                sort(data.peekUnsignedByte(), part)
            }
            if (isLeftOut) {
                data.skipBytes(length)
                missing += length
            } else {
                track.sampleData(data, length, part)
            }
        }

        private fun sort(header: Int, part: Int) {
            val kind = header shr 1 and 0x3F
            isBoth = isBoth || kind == SECOND_LAYER
            isAtBeginning = false
            isLeftOut = isCut && (kind == SECOND_LAYER || kind == HOW_TO_JOIN)
            if (isLeftOut) {
                missing += BEGINNING_BYTES
            } else {
                beginning.position = 0
                track.sampleData(beginning, BEGINNING_BYTES, part)
            }
        }

        /** One with nothing after its beginning is of no kind. */
        private fun dropEmpty() {
            if (isAtBeginning) {
                missing += BEGINNING_BYTES
                isAtBeginning = false
            }
        }

        override fun sampleMetadata(timeUs: Long, flags: Int, size: Int, offset: Int, crypto: TrackOutput.CryptoData?) {
            // Nobody makes files with several pictures in one block. The server can have those.
            if (isCut && offset > 0) {
                throw ParserException.createForUnsupportedContainerFeature("Two layers in blocks of several pictures")
            }

            dropEmpty()
            val kept = if (isCut) flags and C.BUFFER_FLAG_HAS_SUPPLEMENTAL_DATA.inv() else flags
            undecided?.let {
                isCut = !isBoth
                hasGivenBoth = isBoth
                track.format(if (isBoth) it else it.toFirstLayer())
            }
            undecided = null
            val left = size - missing
            begin()
            if (left > 0) {
                track.sampleMetadata(timeUs, kept, left, offset, crypto)
            }
        }
    }
}

package org.everyfin

import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.ColorInfo
import androidx.media3.common.DataReader
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.ParserException
import androidx.media3.common.util.ParsableByteArray
import androidx.media3.common.util.UnstableApi
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.SeekMap
import androidx.media3.extractor.TrackOutput
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

private val MARK = byteArrayOf(0, 0, 0, 1)

/** The first is what a whole picture is, and the others are what Dolby Vision adds to it. */
private const val WHOLE = 20
private const val END = 36
private const val HOW_TO_JOIN = 62
private const val SECOND_LAYER = 63

/** The parameters of a film from a disc: HEVC with 10 bits in the high tier, level 5.1. */
private val PARAMETERS = "00000001420101222000000300b0000003000003009900".chunked(2).map { it.toInt(16).toByte() }.toByteArray()

private val PQ = ColorInfo.Builder()
    .setColorSpace(C.COLOR_SPACE_BT2020)
    .setColorRange(C.COLOR_RANGE_LIMITED)
    .setColorTransfer(C.COLOR_TRANSFER_ST2084)
    .setHdrStaticInfo(byteArrayOf(1, 2, 3))
    .setLumaBitdepth(10)
    .build()

private val RPU = RPUS.first()

private fun newUnit(kind: Int, size: Int = 5_000) = ByteArray(size) { it.toByte() }.also { it[0] = (kind shl 1).toByte() }

fun newFilm(codecs: String = "dvhe.07.06", colours: ColorInfo? = PQ, type: String = MimeTypes.VIDEO_DOLBY_VISION) =
    Format.Builder().setSampleMimeType(type).setCodecs(codecs).setColorInfo(colours)
        .setInitializationData(listOf(PARAMETERS)).build()

private fun wholeOf(vararg units: ByteArray) = units.fold(byteArrayOf()) { all, unit -> all + MARK + unit }

/** Keeps what Media3 gets. */
private class Queue : TrackOutput {
    val bytes = ByteArrayOutputStream()
    val pictures = mutableListOf<ByteArray>()
    val flags = mutableListOf<Int>()
    var format: Format? = null

    override fun format(format: Format) {
        this.format = format
    }

    override fun sampleData(input: DataReader, length: Int, mayEnd: Boolean, part: Int): Int {
        val into = ByteArray(length)
        return input.read(into, 0, length).also { if (it > 0) bytes.write(into, 0, it) }
    }

    override fun sampleData(data: ParsableByteArray, length: Int, part: Int) {
        bytes.write(ByteArray(length).also { data.readBytes(it, 0, length) })
    }

    override fun sampleMetadata(timeUs: Long, flags: Int, size: Int, offset: Int, crypto: TrackOutput.CryptoData?) {
        assertEquals("nothing before it or after it is lost", size + offset, bytes.size())
        pictures += bytes.toByteArray().copyOf(size)
        this.flags += flags
        bytes.reset()
    }
}

/** A file with one track, read as Media3 reads Matroska and MP4. */
private class File(private val type: Int = C.TRACK_TYPE_VIDEO) : Extractor {
    lateinit var track: TrackOutput
    lateinit var second: TrackOutput

    /** MP4 hands on the first bytes of a unit by themselves, to see whether others need it. */
    var headerBytes = 0

    override fun sniff(input: ExtractorInput) = true

    override fun init(output: ExtractorOutput) {
        track = output.track(0, type)
        second = output.track(1, type)
        output.endTracks()
    }

    override fun read(input: ExtractorInput, place: PositionHolder) = Extractor.RESULT_CONTINUE

    override fun seek(position: Long, timeUs: Long) = Unit

    override fun release() = Unit

    fun begin(unit: ByteArray) {
        track.sampleData(ParsableByteArray(MARK), MARK.size)
        val header = minOf(headerBytes, unit.size)
        if (header > 0) {
            track.sampleData(ParsableByteArray(unit), header)
        }
        var at = header
        while (at < unit.size) {
            at += track.sampleData({ into, offset, length ->
                minOf(length, 700).also { unit.copyInto(into, offset, at, at + it) }
            }, unit.size - at, false)
        }
    }

    fun send(vararg units: ByteArray) {
        units.forEach(::begin)
        track.sampleMetadata(0, C.BUFFER_FLAG_KEY_FRAME, units.sumOf { MARK.size + it.size }, 0, null)
    }

    /** As Media3 does with a track that may have more beside its pictures, which mkvmerge says of every film in Dolby Vision. */
    fun sendWithMore(more: ByteArray, vararg units: ByteArray) {
        val size = units.sumOf { MARK.size + it.size }
        val before = ParsableByteArray(4).also { ByteBuffer.wrap(it.data).putInt(size) }
        track.sampleData(before, 4, TrackOutput.SAMPLE_DATA_PART_SUPPLEMENTAL)
        units.forEach(::begin)
        track.sampleData(ParsableByteArray(more), more.size, TrackOutput.SAMPLE_DATA_PART_SUPPLEMENTAL)
        val flags = C.BUFFER_FLAG_KEY_FRAME or C.BUFFER_FLAG_HAS_SUPPLEMENTAL_DATA
        track.sampleMetadata(0, flags, 4 + size + more.size, 0, null)
    }
}

@OptIn(UnstableApi::class)
class FirstLayerTest {
    private val queue = Queue()
    private val file = File()
    private var chosen = Layers.FIRST
    private val first = newUnit(WHOLE)
    private val both = arrayOf(first, newUnit(SECOND_LAYER, 9_000), newUnit(SECOND_LAYER, 1), newUnit(HOW_TO_JOIN, 300))

    /** Otherwise Media3 asks Android whether this is a test, which nobody here can answer. */
    @Before
    fun readStrictly() = ParsableByteArray.setShouldEnforceLimitOnLegacyMethods(true)

    private val sut = FirstLayer { chosen }

    private fun open(film: Format, into: TrackOutput = queue, file: File = this.file, sut: FirstLayer = this.sut): Extractor {
        val opened = sut.outOf(file)
        opened.init(object : ExtractorOutput {
            override fun track(id: Int, type: Int) = into

            override fun endTracks() = Unit

            override fun seekMap(map: SeekMap) = Unit
        })
        file.track.format(film)
        return opened
    }

    @Test
    fun `without a decoder for both, the first layer is a film in HDR10`() {
        open(newFilm())

        val format = queue.format!!
        assertEquals(MimeTypes.VIDEO_H265, format.sampleMimeType)
        assertEquals("hvc1.2.4.H153.B0", format.codecs)
        assertEquals("brightness and all", PQ, format.colorInfo)
        assertEquals(listOf(PARAMETERS), format.initializationData)
    }

    @Test
    fun `it is in HDR10 also where neither the picture nor the file says anything of its colours`() {
        val silent = listOf(null, ColorInfo.Builder().setLumaBitdepth(10).build())
        for ((silent, layers) in silent.flatMap { listOf(it to Layers.FIRST, it to Layers.REWRITTEN) }) {
            val colours = newFilm(colours = silent).showing(layers).colorInfo!!

            assertEquals(C.COLOR_TRANSFER_ST2084, colours.colorTransfer)
            assertEquals(C.COLOR_SPACE_BT2020, colours.colorSpace)
            assertEquals(C.COLOR_RANGE_LIMITED, colours.colorRange)
        }
    }

    @Test
    fun `leaves out what only a decoder for both can read`() {
        for (header in listOf(0, 2)) {
            file.headerBytes = header
            open(newFilm())

            file.send(*both, newUnit(END, 2))
            file.send(first)

            assertArrayEquals("$header", wholeOf(first, newUnit(END, 2)), queue.pictures[0])
            assertArrayEquals("$header", wholeOf(first), queue.pictures[1])
            queue.pictures.clear()
        }
    }

    @Test
    fun `leaves out what Matroska has beside a picture, because its size would not be right any more`() {
        for (more in listOf(byteArrayOf(), ByteArray(40))) {
            open(newFilm())

            file.sendWithMore(more, *both)

            assertArrayEquals(wholeOf(first), queue.pictures.removeAt(0))
            assertEquals(C.BUFFER_FLAG_KEY_FRAME, queue.flags.removeAt(0))
        }
    }

    @Test
    fun `a picture of which nothing is left is none`() {
        open(newFilm())

        file.send(newUnit(HOW_TO_JOIN))
        file.send(byteArrayOf(), first, byteArrayOf())

        assertArrayEquals(wholeOf(first), queue.pictures.single())
    }

    @Test
    fun `begins anew after a jump in the middle of a picture`() {
        val opened = open(newFilm())
        file.begin(newUnit(SECOND_LAYER))
        file.track.sampleData(ParsableByteArray(MARK), MARK.size)

        opened.seek(0, 0)
        file.send(*both)

        assertArrayEquals(wholeOf(first), queue.pictures.single())
    }

    @Test
    fun `a decoder for both gets both, once the first picture has shown that they are there`() {
        chosen = Layers.BOTH
        open(newFilm())
        assertEquals(Layers.UNDECIDED, queue.format!!.layers)

        file.send(*both)

        assertEquals(newFilm().showing(Layers.BOTH), queue.format)
        assertEquals("dvhe.07.06", queue.format!!.codecs)
        assertArrayEquals(wholeOf(*both), queue.pictures.single())
    }

    @Test
    fun `a file that only says that it has two layers never goes to a decoder for both`() {
        chosen = Layers.BOTH
        val howToJoin = newUnit(HOW_TO_JOIN)
        for (begins in listOf(arrayOf(first), arrayOf(first, howToJoin))) {
            open(newFilm())

            file.send(*begins)
            file.send(*both)

            assertEquals(MimeTypes.VIDEO_H265, queue.format!!.sampleMimeType)
            assertEquals(if (begins.size == 1) Layers.MISSING else Layers.FIRST, queue.format!!.layers)
            assertArrayEquals(wholeOf(*begins), queue.pictures.removeAt(0))
            assertArrayEquals(wholeOf(first), queue.pictures.removeAt(0))
        }
    }

    /** A picture of a disc: its first layer, the second, and what Dolby says about it. */
    private fun newPicture(rpu: ByteArray, vararg more: ByteArray) =
        arrayOf(*more, first, newUnit(SECOND_LAYER, 9_000), newUnit(SECOND_LAYER, 1), rpu)

    private fun openForOneLayer(): Extractor {
        assertTrue(DiscDolbyVision.isThere)
        chosen = Layers.REWRITTEN
        return open(newFilm())
    }

    @Test
    fun `a decoder for one layer gets the first with what Dolby says of it, rewritten`() {
        for (header in listOf(0, 2)) {
            file.headerBytes = header
            openForOneLayer()
            assertEquals("until the first picture is there", Layers.UNDECIDED, queue.format!!.layers)
            assertEquals("and yet a video that this device plays", "dvhe.08.06", queue.format!!.codecs)

            for (rpu in RPUS) {
                file.send(*newPicture(rpu.ofDisc))

                assertArrayEquals(rpu.name, wholeOf(first, rpu.expected), queue.pictures.removeAt(0))
            }

            val format = queue.format!!
            assertEquals(MimeTypes.VIDEO_DOLBY_VISION, format.sampleMimeType)
            assertEquals("dvhe.08.06", format.codecs)
            assertEquals("brightness and all", PQ, format.colorInfo)
            assertEquals(listOf(PARAMETERS), format.initializationData)
            assertEquals(Layers.REWRITTEN, format.layers)
        }
    }

    @Test
    fun `a file that only says that it has two layers, or whose first picture is damaged, is HDR10`() {
        val damaged = RPU.ofDisc.copyOf(100)
        val begins = mapOf(
            Layers.MISSING to arrayOf(first),
            Layers.FIRST to newPicture(damaged),
        )
        for ((layers, picture) in begins) {
            openForOneLayer()

            file.send(*picture)
            file.send(*newPicture(RPU.ofDisc))

            assertEquals(MimeTypes.VIDEO_H265, queue.format!!.sampleMimeType)
            assertEquals(layers, queue.format!!.layers)
            assertArrayEquals(wholeOf(first), queue.pictures.removeAt(0))
            assertArrayEquals(wholeOf(first), queue.pictures.removeAt(0))
        }
    }

    @Test
    fun `a file that somebody has rewritten, and that does not say so, stays as it is`() {
        openForOneLayer()

        file.send(first, RPU.expected)

        assertEquals("dvhe.08.06", queue.format!!.codecs)
        assertArrayEquals(wholeOf(first, RPU.expected), queue.pictures.single())
    }

    @Test
    fun `where that is damaged or stops, each picture gets what was said of the one before`() {
        openForOneLayer()
        file.send(*newPicture(RPU.ofDisc))
        queue.pictures.clear()
        val other = RPUS.last { !it.expected.contentEquals(RPU.expected) }

        file.send(*newPicture(RPU.ofDisc.copyOf(100)))
        file.send(*newPicture(newUnit(HOW_TO_JOIN, 100_000)))
        file.send(first)
        file.send(*newPicture(other.ofDisc))
        file.send(first)

        val expected = listOf(RPU, RPU, RPU, other, other).map { wholeOf(first, it.expected) }
        assertEquals(expected.map { it.toHexString() }, queue.pictures.map { it.toHexString() })
    }

    @Test
    fun `what Dolby says comes last, and only the end of the film behind it`() {
        val hash = newUnit(kind = 40, size = 20)
        val end = newUnit(END, 2)
        openForOneLayer()

        file.send(first, RPU.ofDisc, hash)
        file.send(first, RPU.ofDisc, end)
        file.send(first, end)

        assertArrayEquals(wholeOf(first, hash, RPU.expected), queue.pictures[0])
        assertArrayEquals(wholeOf(first, RPU.expected, end), queue.pictures[1])
        assertArrayEquals(wholeOf(first, RPU.expected, end), queue.pictures[2])
    }

    private val colours = "4e01891833c286c41d4c0bb884d03e803d13404200989680000003000180".hexToByteArray()
    private val hdr10Plus = "4e010431b5003c000104014000008080".hexToByteArray()

    /** Together with the brightness of the film in one unit, and what becomes of that beside Dolby Vision. */
    private val shared = "4e01040ab5003c00010401400001900403e8009680".hexToByteArray()
    private val hidden = "4e01050ab5003c00010401400001900403e8009680".hexToByteArray()

    @Test
    fun `beside Dolby Vision there is no HDR10+, and in HDR10 it stays`() {
        val picture = newPicture(RPU.ofDisc, colours, hdr10Plus)

        openForOneLayer()
        file.send(*picture)
        assertArrayEquals(wholeOf(colours, first, RPU.expected), queue.pictures.removeAt(0))

        chosen = Layers.FIRST
        open(newFilm())
        file.send(*picture)
        assertArrayEquals(wholeOf(colours, hdr10Plus, first), queue.pictures.removeAt(0))
    }

    /** As long as one in 4K can be. */
    private val large = newUnit(WHOLE, 3_000_000)

    @Test
    fun `a film that turns out to be HDR10 has HDR10+ from its first picture on`() {
        val second = arrayOf(newUnit(SECOND_LAYER, 9_000), RPU.ofDisc.copyOf(100))
        for (header in listOf(0, 2)) {
            for ((layers, more) in listOf(Layers.MISSING to emptyArray(), Layers.FIRST to second)) {
                file.headerBytes = header
                openForOneLayer()

                file.send(colours, shared, hdr10Plus, first, large, *more)
                file.send(hdr10Plus, first)

                assertEquals(layers, queue.format!!.layers)
                assertArrayEquals("$header, $layers", wholeOf(colours, shared, hdr10Plus, first, large), queue.pictures.removeAt(0))
                assertArrayEquals(wholeOf(hdr10Plus, first), queue.pictures.removeAt(0))
            }
        }
    }

    @Test
    fun `a film in Dolby Vision has no HDR10+ from its first picture on`() {
        openForOneLayer()

        repeat(2) { file.send(colours, shared, hdr10Plus, first, large, RPU.ofDisc, newUnit(END, 2)) }

        val expected = wholeOf(colours, hidden, first, large, RPU.expected, newUnit(END, 2))
        queue.pictures.forEach { assertArrayEquals(expected, it) }
        assertEquals(2, queue.pictures.size)
    }

    @Test
    fun `a jump in the middle of a first picture with HDR10+ leaves nothing of it behind`() {
        val opened = openForOneLayer()
        file.begin(hdr10Plus)
        file.begin(large)

        opened.seek(0, 0)
        file.send(*newPicture(RPU.ofDisc))

        assertArrayEquals(wholeOf(first, RPU.expected), queue.pictures.single())
    }

    @Test
    fun `holds nothing that is longer than what it changes`() {
        val messages = newUnit(kind = 39, size = 100_000)
        openForOneLayer()

        file.send(*newPicture(RPU.ofDisc))
        file.send(*newPicture(newUnit(HOW_TO_JOIN, 100_000), messages))

        assertArrayEquals(wholeOf(messages, first, RPU.expected), queue.pictures[1])
    }

    @Test
    fun `after a jump to where Dolby says nothing, what it said last still counts`() {
        val opened = openForOneLayer()
        file.send(*newPicture(RPU.ofDisc))

        opened.seek(0, 0)
        file.send(first)

        assertArrayEquals(wholeOf(first, RPU.expected), queue.pictures[1])
    }

    @Test
    fun `a jump in the middle of what Dolby says leaves nothing of it behind`() {
        val opened = openForOneLayer()
        file.send(*newPicture(RPU.ofDisc))
        queue.pictures.clear()
        file.begin(RPU.ofDisc.copyOf(50))

        opened.seek(0, 0)
        file.send(*newPicture(RPUS[1].ofDisc))

        assertArrayEquals(wholeOf(first, RPUS[1].expected), queue.pictures.single())
    }

    @Test
    fun `a second layer in a track of its own is never taken for the film`() {
        openForOneLayer()

        file.second.format(newFilm())

        assertEquals(MimeTypes.VIDEO_H265, queue.format!!.sampleMimeType)
        assertEquals(Layers.FIRST, queue.format!!.layers)
    }

    @Test
    fun `takes over once from a decoder for Dolby Vision, and then has nothing more to offer`() {
        for ((layers, picture) in listOf(Layers.BOTH to both, Layers.REWRITTEN to newPicture(RPU.ofDisc))) {
            val sut = FirstLayer { layers }
            open(newFilm(), sut = sut)
            file.send(*picture)

            assertTrue(sut.takeOver())
            open(newFilm(), sut = sut)
            file.send(*picture)

            assertEquals(Layers.FIRST, queue.format!!.layers)
            assertFalse(sut.takeOver())
        }
    }

    @Test
    fun `cannot take over in what never came through here, such as the pieces of a list`() {
        assertFalse(sut.takeOver())
        assertEquals(Layers.BOTH, newFilm().layers)
    }

    @Test
    fun `cannot take over where it plays already`() {
        chosen = Layers.BOTH
        open(newFilm())

        file.send(first)

        assertFalse(sut.takeOver())
    }

    @Test
    fun `leaves blocks of several pictures to the server`() {
        open(newFilm())
        both.forEach(file::begin)

        assertThrows(ParserException::class.java) { file.track.sampleMetadata(0, 0, 100, 100, null) }
    }

    @Test
    fun `leaves every other video alone`() {
        for (other in listOf(newFilm("dvhe.05.06"), newFilm("dvhe.08.06"), newFilm("hvc1.2.4.L153", type = MimeTypes.VIDEO_H265))) {
            open(other)

            file.send(*both)

            assertEquals(other, queue.format)
            assertNull(other.layers)
            assertArrayEquals(wholeOf(*both), queue.pictures.removeAt(0))
        }
    }

    @Test
    fun `sound and subtitles do not even come through here`() {
        val sound = File(C.TRACK_TYPE_AUDIO)

        open(newFilm(), file = sound)

        assertTrue(sound.track === queue)
    }
}

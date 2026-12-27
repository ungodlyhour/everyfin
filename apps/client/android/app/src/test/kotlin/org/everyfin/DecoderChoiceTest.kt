package org.everyfin

import android.content.SharedPreferences
import androidx.annotation.OptIn
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.mediacodec.MediaCodecInfo
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector
import java.lang.reflect.Proxy
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

@OptIn(UnstableApi::class)
class DecoderChoiceTest {
    /** A chip with one decoder for everything, which has a name of its own for Dolby Vision. */
    private val dolbyVision = newDecoder("OMX.RTK.video.decoder", MimeTypes.VIDEO_DOLBY_VISION, "video/dv_hevc")
    private val hevc = newDecoder()
    private val program = newDecoder("c2.android.hevc.decoder", isChip = false)
    private val all = newSelector(dolbyVision, hevc, program)
    private val kept = newPreferences()
    private val blind = BlindDecoders(kept)
    private val sut = DecoderChoice(blind, all)

    private fun DecoderChoice.decodersOf(type: String) = getDecoderInfos(type, false, false)

    @Test
    fun `a decoder that failed is left out for this video, and only for what it failed at`() {
        assertTrue(sut.exclude(dolbyVision))
        assertFalse(sut.exclude(dolbyVision))

        assertEquals(emptyList<MediaCodecInfo>(), sut.decodersOf(MimeTypes.VIDEO_DOLBY_VISION))
        assertEquals(listOf(hevc, program), sut.decodersOf(MimeTypes.VIDEO_H265))
        assertEquals(listOf(dolbyVision), DecoderChoice(blind, all).decodersOf(MimeTypes.VIDEO_DOLBY_VISION))
    }

    @Test
    fun `a blind decoder for Dolby Vision is left out from then on, whatever it calls that`() {
        var found = 0
        blind.onFound = { found++ }

        blind.add(dolbyVision, hasTwoLayers = false)

        val next = DecoderChoice(BlindDecoders(kept), all)
        assertEquals(emptyList<MediaCodecInfo>(), next.decodersOf(MimeTypes.VIDEO_DOLBY_VISION))
        assertEquals("it still decodes the rest", listOf(hevc, program), next.decodersOf(MimeTypes.VIDEO_H265))
        assertEquals(1, found)
    }

    @Test
    fun `any other video can be at fault itself`() {
        blind.add(hevc, hasTwoLayers = false)

        assertEquals(listOf(hevc, program), sut.decodersOf(MimeTypes.VIDEO_H265))
    }

    @Test
    fun `a film in two layers has a decoder where one says so and did not fail with it`() {
        assertTrue(sut.hasForTwoLayers { it == dolbyVision })
        assertFalse("the others are not even asked", sut.hasForTwoLayers { it == hevc })

        sut.exclude(dolbyVision)

        assertFalse(sut.hasForTwoLayers { true })
    }

    @Test
    fun `a decoder that is blind for two layers still shows films with one`() {
        blind.add(dolbyVision, hasTwoLayers = true)

        val next = DecoderChoice(BlindDecoders(kept), all)
        assertFalse(next.hasForTwoLayers { true })
        assertEquals(listOf(dolbyVision), next.decodersOf(MimeTypes.VIDEO_DOLBY_VISION))
    }

    @Test
    fun `a film in two layers only goes to decoders that play both and have shown that before`() {
        val another = newDecoder("OMX.another.decoder", MimeTypes.VIDEO_DOLBY_VISION)
        val forOneLayer = newDecoder("OMX.one.decoder", MimeTypes.VIDEO_DOLBY_VISION)
        val decoders = listOf(dolbyVision, forOneLayer, another)
        blind.add(dolbyVision, hasTwoLayers = true)

        val next = DecoderChoice(blind, newSelector(*decoders.toTypedArray()))
        assertTrue(next.hasForTwoLayers { it != forOneLayer })
        assertFalse(next.hasForTwoLayers { it == dolbyVision })
        assertEquals(listOf(another), next.reduce(decoders, newFilm()) { it != forOneLayer })
    }

    @Test
    fun `every other film may go to a decoder that promises less than it needs`() {
        for (film in listOf(newFilm("dvhe.08.06"), newFilm().toFirstLayer())) {
            assertEquals(listOf(dolbyVision), sut.reduce(listOf(dolbyVision), film) { false })
        }
    }
}

@OptIn(UnstableApi::class)
private fun newSelector(vararg decoders: MediaCodecInfo) =
    MediaCodecSelector { type, _, _ -> decoders.filter { it.mimeType == type } }

@OptIn(UnstableApi::class)
fun newDecoder(
    name: String = "OMX.RTK.video.decoder",
    type: String = MimeTypes.VIDEO_H265,
    alias: String = type,
    isChip: Boolean = true,
): MediaCodecInfo = MediaCodecInfo.newInstance(name, type, alias, null, isChip, !isChip, isChip, false, false)

fun asked(decoder: MediaCodecInfo = newDecoder(), claims: Boolean = true) = Asked(decoder) { claims }

/** Settings that are kept for as long as the test runs, as far as names are kept in them. */
private fun newPreferences(): SharedPreferences {
    val kept = mutableMapOf<String?, Any?>()
    fun <T> newProxy(type: Class<T>, answer: (proxy: Any, name: String, given: List<Any?>) -> Any?): T =
        type.cast(Proxy.newProxyInstance(type.classLoader, arrayOf(type)) { proxy, method, given ->
            answer(proxy, method.name, given.orEmpty().toList())
        })!!
    val editor = newProxy(SharedPreferences.Editor::class.java) { proxy, name, given ->
        when (name) {
            "clear" -> kept.clear()
            "putStringSet" -> kept[given[0] as String?] = given[1]
        }
        if (name == "apply") null else proxy
    }
    return newProxy(SharedPreferences::class.java) { _, name, given ->
        if (name == "edit") editor else kept[given[0] as String?] ?: given[1]
    }
}

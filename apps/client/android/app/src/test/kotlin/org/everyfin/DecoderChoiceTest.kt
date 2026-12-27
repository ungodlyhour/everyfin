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

        blind.add(dolbyVision, layers = null)

        val next = DecoderChoice(BlindDecoders(kept), all)
        assertEquals(emptyList<MediaCodecInfo>(), next.decodersOf(MimeTypes.VIDEO_DOLBY_VISION))
        assertEquals("it still decodes the rest", listOf(hevc, program), next.decodersOf(MimeTypes.VIDEO_H265))
        assertEquals(1, found)
    }

    @Test
    fun `any other video can be at fault itself`() {
        blind.add(hevc, layers = null)

        assertEquals(listOf(hevc, program), sut.decodersOf(MimeTypes.VIDEO_H265))
    }

    private fun DecoderChoice.layersOf(canRewrite: Boolean = true, vararg played: Pair<MediaCodecInfo, Layers>) =
        chooseLayers(newFilm(), { canRewrite }) { decoder, film -> decoder to film.layers in played }

    @Test
    fun `a film in two layers goes to a decoder for both, and else to one for a single layer`() {
        assertEquals(Layers.BOTH, sut.layersOf(played = arrayOf(dolbyVision to Layers.BOTH, dolbyVision to Layers.REWRITTEN)))
        assertEquals(Layers.REWRITTEN, sut.layersOf(played = arrayOf(dolbyVision to Layers.REWRITTEN)))
        assertEquals(Layers.FIRST, sut.layersOf())
        assertEquals("the others are not even asked", Layers.FIRST, sut.layersOf(played = arrayOf(hevc to Layers.BOTH)))
    }

    @Test
    fun `a copy of the app that cannot rewrite it does without Dolby Vision`() {
        assertEquals(Layers.FIRST, sut.layersOf(canRewrite = false, dolbyVision to Layers.REWRITTEN))
        assertEquals(Layers.BOTH, sut.layersOf(canRewrite = false, dolbyVision to Layers.BOTH))
    }

    @Test
    fun `a decoder that failed with this film is not asked again`() {
        sut.exclude(dolbyVision)

        assertEquals(Layers.FIRST, sut.layersOf(played = arrayOf(dolbyVision to Layers.BOTH, dolbyVision to Layers.REWRITTEN)))
    }

    @Test
    fun `a decoder that is blind for two layers may still show the first with Dolby Vision, and other films`() {
        val played = arrayOf(dolbyVision to Layers.BOTH, dolbyVision to Layers.REWRITTEN)
        for ((layers, left) in listOf(Layers.BOTH to Layers.REWRITTEN, Layers.REWRITTEN to Layers.FIRST)) {
            blind.add(dolbyVision, layers)

            val next = DecoderChoice(BlindDecoders(kept), all)
            assertEquals(left, next.layersOf(played = played))
            assertEquals(listOf(dolbyVision), next.decodersOf(MimeTypes.VIDEO_DOLBY_VISION))
        }
    }

    @Test
    fun `a film that had two layers only goes to decoders that play it like that and have shown that before`() {
        val another = newDecoder("OMX.another.decoder", MimeTypes.VIDEO_DOLBY_VISION)
        val forOther = newDecoder("OMX.other.decoder", MimeTypes.VIDEO_DOLBY_VISION)
        val decoders = listOf(dolbyVision, forOther, another)
        for (layers in listOf(Layers.BOTH, Layers.REWRITTEN)) {
            blind.add(dolbyVision, layers)
            val next = DecoderChoice(blind, newSelector(*decoders.toTypedArray()))
            val film = newFilm().showing(layers)

            assertEquals(layers, next.layersOf(played = arrayOf(dolbyVision to layers, another to layers)))
            assertEquals(Layers.FIRST, next.layersOf(played = arrayOf(dolbyVision to layers)))
            assertEquals(listOf(another), next.reduce(decoders + hevc, film) { decoder, _ -> decoder != forOther })
        }
    }

    @Test
    fun `every other film may go to a decoder that promises less than it needs`() {
        for (film in listOf(newFilm("dvhe.08.06"), newFilm().showing(Layers.FIRST), newFilm().showing(Layers.UNDECIDED))) {
            assertEquals(listOf(dolbyVision), sut.reduce(listOf(dolbyVision), film) { _, _ -> false })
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

package org.everyfin

import dalvik.system.BaseDexClassLoader
import java.nio.ByteBuffer

private const val LIBRARY = "disc_dolby_vision"

/**
 * An untouched copy of a UHD disc has Dolby Vision in two layers (profile 7), and hardly any device has a decoder for that. The
 * first layer is a whole picture in HDR10. For that one alone (profile 8.1) many have a decoder, once what Dolby says about each
 * picture is rewritten: a unit of kind 62 in HEVC. libdovi does that, see `apps/client/android/dolby_vision`.
 */
object DiscDolbyVision {
    // The answers, as in `lib.rs` there.

    /** It is no such unit, or damaged. */
    const val UNREADABLE = -1

    /** It is of another profile than 7, and needs no rewriting. */
    const val OTHER_PROFILE = -2

    /** One of the places is not within its buffer, a buffer is not direct, or there is no room for what was made. */
    const val NO_ROOM = -3

    /**
     * Whether this copy of the app has the library. One that was built without `tool/build_android.sh` lacks it. This only looks
     * for it, as Android does before it loads one, so that a start can ask.
     */
    val isIncluded get() = (javaClass.classLoader as? BaseDexClassLoader)?.findLibrary(LIBRARY) != null

    /** Whether it can be used. It is loaded when somebody asks for the first time, so no start waits for it. */
    val isThere by lazy { load(LIBRARY) }

    internal fun load(library: String) = runCatching { System.loadLibrary(library) }.isSuccess

    /**
     * Rewrites one [unit], which has [length] bytes from [start] on and begins with its header, not with what stands between two
     * units. It is written into [to], from [at] on. Says how long it is there, or gives one of the answers above and writes
     * nothing. Both may be the same buffer. Only when [isThere], and never into a buffer that is read-only: nobody looks for that.
     */
    external fun rewrite(unit: ByteBuffer, start: Int, length: Int, to: ByteBuffer, at: Int): Int
}

package org.everyfin

/** How Flutter drew before Impeller, with Skia. */
const val WITH_SKIA = "--enable-impeller=false"

/**
 * What the engine is told on a device of this [maker]. Flutter counts it once for each process, so whoever begins the engine
 * first has to say it, also where nobody sees a page. On a Shield TV everything that Impeller draws is garbled, and Flutter's
 * own list of drivers that it leaves alone does not have this one.
 */
fun findEngineFlags(maker: String) = if (maker.equals("NVIDIA", ignoreCase = true)) listOf(WITH_SKIA) else emptyList()

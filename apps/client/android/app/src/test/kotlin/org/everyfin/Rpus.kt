package org.everyfin

/** What Dolby says about a picture [ofDisc], and what dovi_tool makes of it. */
class Rpu(val name: String, val ofDisc: ByteArray, val expected: ByteArray)

val RPUS = Rpu::class.java.getResource("/rpus.txt")!!.readText().trim().lines().filter { !it.startsWith("#") }.map {
    val (name, ofDisc, expected) = it.split(" ")
    Rpu(name, ofDisc.hexToByteArray(), expected.hexToByteArray())
}

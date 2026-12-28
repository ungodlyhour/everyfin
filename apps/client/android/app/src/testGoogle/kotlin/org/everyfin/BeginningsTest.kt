package org.everyfin

import org.everyfin.cast.SENDING
import org.junit.Assert.assertEquals
import org.junit.Test

class BeginningsTest {
    @Test
    fun `a phone that has lost its Play services since the last cast tells nothing of that by itself`() {
        assertEquals(true, isUnwanted(SENDING) { false })
        assertEquals(false, isUnwanted(SENDING) { true })
    }

    @Test
    fun `all else begins without a question about Play services`() {
        assertEquals(false, isUnwanted("org.everyfin.PlayService") { throw AssertionError("Nobody has to know") })
    }
}

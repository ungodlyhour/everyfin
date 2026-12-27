package org.everyfin.cast

import com.google.android.gms.cast.CastStatusCodes
import org.junit.Assert.assertEquals
import org.junit.Test

class EndingTest {
    @Test
    fun `a device that nothing gets to is lost`() {
        assertEquals("lost", describeEnd(CastStatusCodes.NETWORK_ERROR))
        assertEquals("lost", describeEnd(CastStatusCodes.TIMEOUT))
    }

    @Test
    fun `a page that has gone while the device is there has made way for something else`() {
        assertEquals("cleared", describeEnd(CastStatusCodes.SUCCESS))
        assertEquals("cleared", describeEnd(CastStatusCodes.APPLICATION_NOT_RUNNING))
    }
}

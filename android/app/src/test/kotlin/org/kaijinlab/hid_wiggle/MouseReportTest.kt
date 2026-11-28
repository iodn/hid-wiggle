package org.kaijinlab.hid_wiggle

import org.junit.Assert.*
import org.junit.Test

class MouseReportTest {
    @Test fun signedDirectionsAndWheelRemainSignedBytes() {
        assertArrayEquals(byteArrayOf(0, -127, 127, -1), HidSpec.mouseReport(-127, 127, -1, 0))
        assertArrayEquals(byteArrayOf(0, 127, -127, 1), HidSpec.mouseReport(127, -127, 1, 0))
    }
    @Test fun outOfRangeMovementIsClampedWithoutWrapping() {
        assertArrayEquals(byteArrayOf(7, 127, -127, 127), HidSpec.mouseReport(1920, -1920, 500, 255))
    }
    @Test fun idleAndReleasedButtonsAreAllZero() {
        assertArrayEquals(ByteArray(4), HidSpec.mouseReport(0, 0, 0, 0))
    }
}

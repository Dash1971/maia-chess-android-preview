package com.dash1971.maia_chess

/** Android ApplicationExitInfo reasons; no permissions or telemetry required. */
internal object SessionRecoveryPolicy {
    fun failed(reason: Int?, status: Int?, importance: Int? = null): Boolean =
        reason in setOf(4, 5, 6, 7) ||
            (reason == 2 && importance != null && importance <= 200) ||
            (reason == 1 && status != null && status != 0)

    // Package update exit reasons are not available on every supported Android
    // version. The package timestamp also identifies an update since the marker.
    // Without exit reports, a crash followed by an update may retry once; a new
    // crash writes a fresh marker and the ordinary restore guard still blocks.
    fun updated(reason: Int?, lastUpdateMs: Long?, restoreStartedMs: Long?): Boolean =
        reason == 16 ||
            (lastUpdateMs != null && restoreStartedMs != null && restoreStartedMs > 0 &&
                lastUpdateMs > restoreStartedMs)
}

package com.dash1971.maia_chess

fun sessionRecoveryPolicyTests() {
    // Java/native crash, ANR and initialization failure remain failures at any importance.
    for (reason in listOf(4, 5, 6, 7)) {
        check(SessionRecoveryPolicy.failed(reason, 0))
        check(SessionRecoveryPolicy.failed(reason, 0, 400))
    }
    for (importance in listOf(100, 125, 150, 200)) {
        check(SessionRecoveryPolicy.failed(2, 9, importance))
    }
    for (importance in listOf(null, 230, 300, 400, 1000)) {
        check(!SessionRecoveryPolicy.failed(2, 9, importance))
    }
    check(SessionRecoveryPolicy.updated(16, null, null))
    check(SessionRecoveryPolicy.updated(10, 2000L, 1000L))
    check(SessionRecoveryPolicy.updated(null, 2000L, 1000L))
    check(!SessionRecoveryPolicy.updated(null, null, 1000L))
    check(!SessionRecoveryPolicy.updated(10, 1000L, 2000L))
    check(!SessionRecoveryPolicy.updated(10, 1000L, 1000L))
    // Stockfish's fatal FEN rejection calls exit(1), not necessarily SIGABRT.
    check(SessionRecoveryPolicy.failed(1, 1))
    check(!SessionRecoveryPolicy.failed(1, 0))
    check(!SessionRecoveryPolicy.failed(null, null))
    // Low memory, user stop, app update, permission change: ordinary restore.
    for (reason in listOf(0, 3, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18)) {
        check(!SessionRecoveryPolicy.failed(reason, 0))
    }
}

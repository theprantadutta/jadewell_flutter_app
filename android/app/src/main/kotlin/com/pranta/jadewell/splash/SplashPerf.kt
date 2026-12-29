package com.pranta.jadewell.splash

import android.util.Log
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Frame timings of the native splash, for tool/perf/splash.sh. Off unless
 * `adb shell setprop log.tag.JWPERF DEBUG` was run, so it also measures a
 * release build and costs nothing otherwise.
 *
 * A gap is the time between two drawn frames; a 60 Hz frame was missed when it
 * is longer than 1.5 frames. "work" is the time spent drawing one frame.
 */
internal class SplashPerf private constructor() {
    private val at = LongArray(MAX)
    private val work = LongArray(MAX)
    private var count = 0

    /** One frame: its vsync, and when drawing it started and ended. */
    fun frame(vsyncNanos: Long, startNanos: Long, endNanos: Long) {
        if (count == MAX) return
        at[count] = vsyncNanos
        work[count++] = endNanos - startNanos
    }

    fun report() {
        if (count < 2) return
        var missed = 0
        var worst = 0L
        val slow = StringBuilder()
        for (i in 1 until count) {
            val gap = at[i] - at[i - 1]
            worst = max(worst, gap)
            if (gap <= BUDGET * 3 / 2) continue
            missed += max(1, (gap.toFloat() / BUDGET).roundToInt() - 1)
            slow.append(" +${(at[i - 1] - at[0]) / 1_000_000}:${gap / 1_000_000}ms")
        }
        val draw = work.copyOf(count).apply { sort() }
        fun ms(nanos: Long) = "%.1f".format(java.util.Locale.ROOT, nanos / 1e6)
        Log.d(
            TAG,
            "JWPERF seg=splash_native frames=$count time=${(at[count - 1] - at[0]) / 1_000_000}ms missed=$missed " +
                "gap_max=${ms(worst)} work_p50=${ms(draw[count / 2])} work_max=${ms(draw[count - 1])} slow:$slow",
        )
    }

    companion object {
        private const val TAG = "JWPERF"
        private const val MAX = 1200
        private const val BUDGET = 16_666_667L

        fun create(): SplashPerf? = if (Log.isLoggable(TAG, Log.DEBUG)) SplashPerf() else null
    }
}

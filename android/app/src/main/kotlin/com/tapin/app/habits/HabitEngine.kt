// Ported from Loop Habit Tracker 2.3.1 (https://github.com/iSoron/uhabits),
// copyright (C) Alinson Santos Xavier and contributors, GPL-3.0-or-later.

package com.tapin.app.habits

import java.time.LocalDate
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sqrt

/**
 * The same sums as lib/features/habits/domain, for the widgets and reminders,
 * which run while Flutter does not. A test holds the two against each other.
 */
class HabitData(
    val id: String,
    val name: String,
    val question: String,
    val color: Int,
    val numerical: Boolean,
    val numerator: Int,
    val denominator: Int,
    val atMost: Boolean,
    val target: Double,
    val unit: String,
    /** Hour, minute and the weekdays as bits from Saturday. */
    val reminder: Triple<Int, Int, Int>?,
    val entries: Map<Long, Int>,
    /** Earlier goals, oldest first: each held up to and including its day. */
    val past: List<Goal> = emptyList(),
) {
    class Goal(val until: Long, val numerator: Int, val denominator: Int, val target: Double)

    class Interval(val begin: Long, val center: Long, val end: Long)
    class Streak(val start: Long, val end: Long) {
        val length get() = end - start + 1
    }

    class TargetRow(val bucket: Bucket, val value: Double, val target: Double)

    enum class Bucket { DAY, WEEK, MONTH, QUARTER, YEAR }

    val perDay get() = numerator.toDouble() / denominator

    private fun goalOn(day: Long): Goal? = past.firstOrNull { day <= it.until }

    fun numeratorOn(day: Long): Int = goalOn(day)?.numerator ?: numerator
    fun denominatorOn(day: Long): Int = goalOn(day)?.denominator ?: denominator
    fun targetOn(day: Long): Double = goalOn(day)?.target ?: target

    val computed: Map<Long, Int> by lazy { compute() }

    private fun compute(): Map<Long, Int> {
        if (numerical) return entries
        val done = entries.filterValues { it == YES }.keys.sortedDescending()
        val result = HashMap<Long, Int>()
        // Each stretch of days with the frequency it had; what one covers
        // stops at its end.
        var start: Long? = null
        val spans = ArrayList<Triple<Long?, Long?, Pair<Int, Int>>>()
        for (g in past) {
            spans.add(Triple(start, g.until, g.numerator to g.denominator))
            start = g.until + 1
        }
        spans.add(Triple(start, null, numerator to denominator))
        for ((from, to, f) in spans) {
            val within = done.filter { (from == null || it >= from) && (to == null || it <= to) }
            for (interval in intervals(within, f.first, f.second)) {
                val b = if (from == null) interval.begin else max(from, interval.begin)
                val e = if (to == null) interval.end else min(to, interval.end)
                for (d in b..e) result[d] = AUTO
            }
        }
        for ((d, v) in entries) if (d !in result || v == SKIP || v == YES) result[d] = v
        return result.filterValues { it != UNKNOWN }
    }

    private fun intervals(done: List<Long>, numerator: Int, denominator: Int): List<Interval> {
        val intervals = ArrayList<Interval>()
        for (i in numerator - 1 until done.size) {
            val begin = done[i]
            val center = done[i - numerator + 1]
            var size = denominator.toLong()
            if (denominator == 30 || denominator == 31) {
                val date = LocalDate.ofEpochDay(begin)
                val length = date.lengthOfMonth()
                size = (if (date.dayOfMonth == length) date.plusDays(1).lengthOfMonth() else length).toLong()
            }
            if (center - begin < size) intervals.add(Interval(begin, center, begin + size - 1))
        }
        for (i in 1 until intervals.size) {
            val current = intervals[i]
            val gap = current.end - intervals[i - 1].begin
            if (gap >= 0) {
                val shift = min(current.end - current.center, gap + 1)
                intervals[i] = Interval(current.begin - shift, current.center, current.end - shift)
            }
        }
        return intervals
    }

    fun on(day: Long): Int = computed[day] ?: UNKNOWN

    fun completedOn(day: Long): Boolean {
        val v = on(day)
        return if (numerical) !atMost && v / 1000.0 >= targetOn(day) else v != NO && v != UNKNOWN
    }

    private fun oldest(today: Long): Long = computed.keys.minOrNull() ?: today

    /** The score on every day from [first] to today, oldest first. */
    fun scores(today: Long): Pair<Long, DoubleArray> {
        val from = min(oldest(today), today)
        if (past.isNotEmpty()) return from to scoresByGoal(from, today)
        var num = numerator
        var den = denominator
        if (!numerical && perDay < 1) {
            num *= 2
            den *= 2
        }
        var rolling = 0.0
        var score = if (numerical && atMost) 1.0 else 0.0
        val multiplier = 0.5.pow(sqrt(perDay) / 13.0)
        val out = DoubleArray((today - from + 1).toInt())
        for (day in from..today) {
            val v = on(day)
            val leaving = day - den
            var worth: Double
            if (numerical) {
                rolling += max(0, v)
                if (leaving >= from) rolling -= max(0, on(leaving))
                val sum = rolling / 1000
                worth = when {
                    !atMost -> if (target > 0) min(1.0, sum / target) else 1.0
                    target > 0 -> (1 - (sum - target) / target).coerceIn(0.0, 1.0)
                    else -> if (sum > 0) 0.0 else 1.0
                }
            } else {
                if (v == YES) rolling += 1
                if (leaving >= from && on(leaving) == YES) rolling -= 1
                worth = min(1.0, rolling / num)
            }
            if (v != SKIP) score = score * multiplier + worth * (1 - multiplier)
            out[(day - from).toInt()] = score
        }
        return from to out
    }

    /** [scores] when the goal changed: each day with the goal it had. */
    private fun scoresByGoal(from: Long, today: Long): DoubleArray {
        var score = if (numerical && atMost) 1.0 else 0.0
        val out = DoubleArray((today - from + 1).toInt())
        for (day in from..today) {
            var num = numeratorOn(day)
            var den = denominatorOn(day)
            val perDay = num.toDouble() / den
            if (!numerical && perDay < 1) {
                num *= 2
                den *= 2
            }
            val first = max(from, day - den + 1)
            val v = on(day)
            if (v != SKIP) {
                val worth = if (numerical) {
                    var sum = 0.0
                    for (d in first..day) sum += max(0, on(d))
                    sum /= 1000
                    val target = targetOn(day)
                    when {
                        !atMost -> if (target > 0) min(1.0, sum / target) else 1.0
                        target > 0 -> (1 - (sum - target) / target).coerceIn(0.0, 1.0)
                        else -> if (sum > 0) 0.0 else 1.0
                    }
                } else {
                    var done = 0
                    for (d in first..day) if (on(d) == YES) done++
                    min(1.0, done.toDouble() / num)
                }
                val multiplier = 0.5.pow(sqrt(perDay) / 13.0)
                score = score * multiplier + worth * (1 - multiplier)
            }
            out[(day - from).toInt()] = score
        }
        return out
    }

    /** Newest first. The streaks may run past today, where the frequency does. */
    fun bestStreaks(today: Long, limit: Int): List<Streak> {
        val found = ArrayList<Streak>()
        var end: Long? = null
        val from = oldest(today)
        for (day in today + 30 downTo min(from, today + 30)) {
            val v = on(day)
            val met = when {
                !numerical -> v > 0
                !atMost -> v / 1000.0 >= targetOn(day)
                else -> v != UNKNOWN && v / 1000.0 <= targetOn(day)
            }
            if (met) {
                val e = end ?: day
                end = e
                if (day == from) found.add(Streak(day, e))
            } else if (end != null) {
                found.add(Streak(day + 1, end))
                end = null
            }
        }
        return found.sortedWith(compareByDescending<Streak> { it.length }.thenByDescending { it.end })
            .take(limit).sortedByDescending { it.end }
    }

    private fun worth(v: Int): Double =
        if (!numerical) (if (v == YES) 1.0 else 0.0) else if (v == SKIP) 0.0 else max(0, v) / 1000.0

    /** The average score in each bucket, newest first. */
    fun scoresBy(bucket: Bucket, today: Long, firstWeekday: Int): List<Pair<Long, Double>> {
        val (from, all) = scores(today)
        return (today downTo from).groupBy { startOf(bucket, it, firstWeekday) }
            .map { (start, days) -> start to days.map { all[(it - from).toInt()] }.average() }
    }

    fun targets(today: Long, firstWeekday: Int): List<TargetRow> {
        val daily = target / denominator
        val date = LocalDate.ofEpochDay(today)
        val monthly = denominator == 30 || denominator == 31
        class Span(val bucket: Bucket, val days: Int, val weeks: Int, val months: Int)
        return listOf(
            Span(Bucket.DAY, 1, 0, 0),
            Span(Bucket.WEEK, 7, 1, 0),
            Span(Bucket.MONTH, date.lengthOfMonth(), date.lengthOfMonth() / 7, 1),
            Span(Bucket.QUARTER, 91, 13, 3),
            Span(Bucket.YEAR, date.lengthOfYear(), 52, 12),
        ).filterNot {
            (it.bucket == Bucket.DAY && denominator > 1) || (it.bucket == Bucket.WEEK && denominator > 7)
        }.map { s ->
            val start = startOf(s.bucket, today, firstWeekday)
            // A goal that changed inside this period: each day at its own.
            val changed = past.isNotEmpty() && past.last().until >= start
            fun dailyOn(d: Long) = if (changed) targetOn(d) / denominatorOn(d) else daily
            var goal = when {
                changed -> (start until start + s.days).sumOf { dailyOn(it) }
                denominator == 7 && s.weeks > 0 -> target * s.weeks
                monthly && s.months > 0 -> target * s.months
                else -> daily * s.days
            }
            var value = 0.0
            for (d in start..today) {
                value += worth(on(d))
                if (on(d) == SKIP) goal -= dailyOn(d)
            }
            TargetRow(s.bucket, value, max(0.0, goal))
        }
    }

    /** By month, then weekday from Monday: how often, out of how often it could be. */
    fun frequency(): Map<Long, DoubleArray> {
        val out = HashMap<Long, DoubleArray>()
        for ((d, v) in entries) {
            val w = worth(v)
            if (w == 0.0) continue
            val date = LocalDate.ofEpochDay(d)
            out.getOrPut(date.withDayOfMonth(1).toEpochDay()) { DoubleArray(7) }[date.dayOfWeek.value - 1] += w
        }
        return out
    }

    fun remindsOn(day: Long): Boolean {
        val days = reminder?.third ?: return false
        return days and (1 shl ((LocalDate.ofEpochDay(day).dayOfWeek.value + 1) % 7)) != 0
    }

    companion object {
        const val UNKNOWN = -1
        const val NO = 0
        const val AUTO = 1
        const val YES = 2
        const val SKIP = 3

        fun nextToggle(v: Int, skip: Boolean, question: Boolean): Int = when (v) {
            AUTO -> YES
            YES -> if (skip) SKIP else NO
            SKIP -> NO
            NO -> if (question) UNKNOWN else YES
            else -> YES
        }

        fun startOf(bucket: Bucket, day: Long, firstWeekday: Int): Long {
            val date = LocalDate.ofEpochDay(day)
            return when (bucket) {
                Bucket.DAY -> day
                Bucket.WEEK -> day - (date.dayOfWeek.value - firstWeekday + 7) % 7
                Bucket.MONTH -> date.withDayOfMonth(1).toEpochDay()
                Bucket.QUARTER -> LocalDate.of(date.year, (date.monthValue - 1) / 3 * 3 + 1, 1).toEpochDay()
                Bucket.YEAR -> date.withDayOfYear(1).toEpochDay()
            }
        }
    }
}

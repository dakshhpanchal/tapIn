package com.tapin.app.habits

import org.junit.Assert.assertEquals
import org.junit.Test

/** Holds the Kotlin engine to what the Dart one says; see habit_engine_parity_test.dart. */
class HabitEngineTest {
    @Test
    fun agreesWithDart() {
        val lines = javaClass.getResource("/habit_engine.txt")!!.readText().lines().filter { it.isNotEmpty() }
        assertEquals(300, lines.size)
        lines.forEachIndexed { n, line ->
            val f = line.split('|')
            fun list(i: Int) = f[i].split(',').filter { it.isNotEmpty() }
            val today = f[0].toLong()
            val first = f[1].toInt()
            val h = HabitData(
                "x", "n", "", 0, f[2] == "1", f[3].toInt(), f[4].toInt(), f[5] == "1", f[6].toDouble(), "", null,
                list(7).associate { e -> e.split(':').let { it[0].toLong() to it[1].toInt() } },
                list(15).map { g ->
                    g.split(':').let { HabitData.Goal(it[0].toLong(), it[1].toInt(), it[2].toInt(), it[3].toDouble()) }
                },
            )
            assertEquals("computed $n", list(8), h.computed.filterKeys { it <= today + 40 }.toSortedMap().map { "${it.key}:${it.value}" })
            val (from, scores) = h.scores(today)
            list(9).forEachIndexed { i, s ->
                val day = today - 5 + i
                val got = if (day < from) 0.0 else scores[(day - from).toInt()]
                assertEquals("score $n", s.toDouble(), got, 1e-8)
            }
            assertEquals("streaks $n", list(10), h.bestStreaks(today, 10).map { "${it.start}:${it.end}" })
            list(11).forEachIndexed { i, s ->
                val (start, value) = s.split(':')
                val got = h.scoresBy(HabitData.Bucket.entries[i], today, first).last()
                assertEquals("bucket $n", start.toLong(), got.first)
                assertEquals("bucket $n", value.toDouble(), got.second, 1e-8)
            }
            val targets = h.targets(today, first)
            assertEquals(list(12).size, targets.size)
            list(12).zip(targets).forEach { (s, t) ->
                val (b, value, target) = s.split(':')
                assertEquals(b.toInt(), t.bucket.ordinal)
                assertEquals("value $n", value.toDouble(), t.value, 1e-5)
                assertEquals("target $n", target.toDouble(), t.target, 1e-5)
            }
            val frequency = h.frequency().toSortedMap()
            assertEquals(list(13).size, frequency.size)
            list(13).zip(frequency.entries).forEach { (s, e) ->
                val (month, values) = s.split(':')
                assertEquals(month.toLong(), e.key)
                values.split('/').zip(e.value.toList()).forEach { (a, b) -> assertEquals("frequency $n", a.toDouble(), b, 1e-3) }
            }
            assertEquals("completed $n", f[14] == "1", h.completedOn(today))
        }
    }

    @Test
    fun remindersCountWeekdaysFromSaturday() {
        fun on(days: Int, day: Long) = HabitData(
            "x", "n", "", 0, false, 1, 1, false, 0.0, "", Triple(8, 0, days), emptyMap(),
        ).remindsOn(day)
        val wednesday = java.time.LocalDate.of(2026, 12, 2).toEpochDay()
        assertEquals(true, on(16, wednesday))
        assertEquals(false, on(111, wednesday))
        assertEquals(true, on(1, wednesday + 3))
    }
}

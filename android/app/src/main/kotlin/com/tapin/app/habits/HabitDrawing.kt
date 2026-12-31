// The widgets follow those of Loop Habit Tracker 2.3.1
// (https://github.com/iSoron/uhabits), GPL-3.0-or-later.

package com.tapin.app.habits

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Typeface
import android.text.TextPaint
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.time.format.TextStyle
import java.util.Locale
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

object HabitColors {
    val light = intArrayOf(
        0xFFD32F2F.toInt(), 0xFFE64A19.toInt(), 0xFFF57C00.toInt(), 0xFFFF8F00.toInt(),
        0xFFF9A825.toInt(), 0xFFAFB42B.toInt(), 0xFF7CB342.toInt(), 0xFF388E3C.toInt(),
        0xFF00897B.toInt(), 0xFF00ACC1.toInt(), 0xFF039BE5.toInt(), 0xFF1976D2.toInt(),
        0xFF303F9F.toInt(), 0xFF5E35B1.toInt(), 0xFF8E24AA.toInt(), 0xFFD81B60.toInt(),
        0xFF5D4037.toInt(), 0xFF424242.toInt(), 0xFF757575.toInt(), 0xFF9E9E9E.toInt(),
    )
    val dark = intArrayOf(
        0xFFEF9A9A.toInt(), 0xFFFFAB91.toInt(), 0xFFFFCC80.toInt(), 0xFFFFECB3.toInt(),
        0xFFFFF59D.toInt(), 0xFFE6EE9C.toInt(), 0xFFC5E1A5.toInt(), 0xFF69F0AE.toInt(),
        0xFF80CBC4.toInt(), 0xFF80DEEA.toInt(), 0xFF81D4FA.toInt(), 0xFF64B5F6.toInt(),
        0xFF9FA8DA.toInt(), 0xFFB39DDB.toInt(), 0xFFCE93D8.toInt(), 0xFFF48FB1.toInt(),
        0xFFBCAAA4.toInt(), 0xFFF5F5F5.toInt(), 0xFFE0E0E0.toInt(), 0xFF9E9E9E.toInt(),
    )
}

enum class WidgetKind { CHECKMARK, HISTORY, SCORE, STREAKS, FREQUENCY, TARGET }

/** Draws one habit's widget into a bitmap. */
class HabitDrawing(
    private val snapshot: HabitStore.Snapshot,
    private val habit: HabitData,
    private val w: Int,
    private val h: Int,
    private val dp: Float,
    dark: Boolean,
) {
    // surface, border, textMuted and textStrong of AppPalette in Dart.
    private val card = if (dark) 0xFF181822.toInt() else 0xFFFFFFFF.toInt()
    private val muted = if (dark) 0xFF2E2E42.toInt() else 0xFFE1E0F2.toInt()
    private val grid = muted
    private val faint = if (dark) 0xFFA3A1B8.toInt() else 0xFF6B6880.toInt()
    private val strong = if (dark) 0xFFEDEBFA.toInt() else 0xFF2B2A33.toInt()
    private val color = (if (dark) HabitColors.dark else HabitColors.light)[habit.color.coerceIn(0, 19)]
    private val today = snapshot.today()
    private val locale = Locale.getDefault()
    private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private val stroke = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND
    }
    private val text = TextPaint(Paint.ANTI_ALIAS_FLAG)
    private val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
    private val canvas = Canvas(bitmap)
    private val pad = min(12 * dp, w * 0.07f)

    fun draw(kind: WidgetKind): Bitmap {
        if (kind == WidgetKind.CHECKMARK) {
            checkmark()
            return bitmap
        }
        background(card)
        val titleSize = 13 * dp
        val top = pad + titleSize * 1.5f
        label(habit.name, w / 2f, pad + titleSize, titleSize, color, w - 2 * pad, bold = true)
        val area = RectF(pad, top, w - pad, h - pad)
        if (area.width() < 8 * dp || area.height() < 8 * dp) return bitmap
        when (kind) {
            WidgetKind.HISTORY -> history(area)
            WidgetKind.SCORE -> score(area)
            WidgetKind.STREAKS -> streaks(area)
            WidgetKind.FREQUENCY -> frequency(area)
            else -> target(area)
        }
        return bitmap
    }

    private fun background(c: Int) {
        fill.color = c
        canvas.drawRoundRect(RectF(0f, 0f, w.toFloat(), h.toFloat()), 20 * dp, 20 * dp, fill)
    }

    private fun label(
        s: String,
        x: Float,
        baseline: Float,
        size: Float,
        c: Int,
        width: Float,
        bold: Boolean = false,
        align: Paint.Align = Paint.Align.CENTER,
    ) {
        text.color = c
        text.textSize = size
        text.textAlign = align
        text.typeface = if (bold) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
        var shown = s
        if (text.measureText(s) > width) {
            val fits = text.breakText(s, true, max(0f, width - text.measureText("…")), null)
            shown = s.substring(0, fits).trimEnd() + "…"
        }
        canvas.drawText(shown, x, baseline, text)
    }

    private fun mix(a: Int, b: Int, t: Float): Int {
        fun m(x: Int, y: Int) = (x + (y - x) * t).roundToInt().coerceIn(0, 255)
        return Color.rgb(
            m(Color.red(a), Color.red(b)),
            m(Color.green(a), Color.green(b)),
            m(Color.blue(a), Color.blue(b)),
        )
    }

    private fun on(c: Int) = if (Color.luminance(c) > 0.4f) 0xDD000000.toInt() else Color.WHITE

    private fun date(day: Long) = LocalDate.ofEpochDay(day)

    private fun checkmark() {
        val v = habit.on(today)
        val done = if (habit.numerical) habit.completedOn(today) else v > 0
        val back = if (done) color else card
        val ink = if (done) on(color) else faint
        background(back)
        val nameSize = min(13 * dp, w * 0.15f)
        val nameRoom = if (h > w * 0.8f) nameSize * 1.8f else 0f
        val size = min(w - 2 * pad, h - 2 * pad - nameRoom)
        if (size <= 0) return
        val cx = w / 2f
        val cy = (h - nameRoom) / 2f
        val thick = size * 0.09f
        val r = size / 2 - thick / 2
        stroke.strokeWidth = thick
        stroke.color = mix(back, ink, 0.2f)
        canvas.drawCircle(cx, cy, r, stroke)
        stroke.color = ink
        val scores = habit.scores(today).second
        val score = (scores.lastOrNull() ?: 0.0).toFloat()
        stroke.strokeCap = Paint.Cap.BUTT
        canvas.drawArc(RectF(cx - r, cy - r, cx + r, cy + r), -90f, 360f * score, false, stroke)
        stroke.strokeCap = Paint.Cap.ROUND
        if (habit.numerical && v != HabitData.SKIP) {
            val s = short(max(0, v) / 1000.0)
            val hasUnit = habit.unit.isNotBlank()
            label(s, cx, cy + size * (if (hasUnit) 0.04f else 0.1f), size * 0.27f, ink, size * 0.7f, bold = true)
            if (hasUnit) label(habit.unit, cx, cy + size * 0.2f, size * 0.13f, ink, size * 0.6f)
        } else {
            mark(v, cx, cy, size * 0.17f, ink)
        }
        if (nameRoom > 0) label(habit.name, cx, h - pad, nameSize, ink, w - 2 * pad, bold = true)
    }

    private fun mark(v: Int, cx: Float, cy: Float, r: Float, ink: Int) {
        stroke.strokeWidth = r * 0.36f
        stroke.color = if (v == HabitData.AUTO) Color.argb(140, Color.red(ink), Color.green(ink), Color.blue(ink)) else ink
        when {
            v == HabitData.YES || v == HabitData.AUTO -> canvas.drawPath(
                Path().apply {
                    moveTo(cx - r, cy + r * 0.05f)
                    lineTo(cx - r * 0.3f, cy + r * 0.75f)
                    lineTo(cx + r, cy - r * 0.65f)
                },
                stroke,
            )
            v == HabitData.SKIP -> canvas.drawLine(cx - r, cy, cx + r, cy, stroke)
            v == HabitData.UNKNOWN && snapshot.question ->
                label("?", cx, cy + r * 0.85f, r * 2.4f, ink, r * 3, bold = true)
            else -> {
                val d = r * 0.75f
                canvas.drawLine(cx - d, cy - d, cx + d, cy + d, stroke)
                canvas.drawLine(cx - d, cy + d, cx + d, cy - d, stroke)
            }
        }
    }

    private fun weekday(i: Int) =
        java.time.DayOfWeek.of(i).getDisplayName(TextStyle.SHORT, locale)

    private fun history(area: RectF) {
        val s = min(area.height() / 8, 30 * dp)
        val size = s * 0.4f
        val names = s * 1.4f
        val columns = max(1, ((area.width() - names) / s).toInt())
        val first = snapshot.firstWeekday
        val week = HabitData.startOf(HabitData.Bucket.WEEK, today, first)
        val right = area.right - names
        for (r in 0 until 7) {
            label(weekday((first + r - 1) % 7 + 1), area.right, area.top + s * (r + 1) + s * 0.65f, size, faint, names - 3 * dp, align = Paint.Align.RIGHT)
        }
        for (c in 0 until columns) {
            val start = week - 7L * c
            val x = right - s * (c + 1)
            val d = date(start)
            val before = date(start - 7)
            val head = when {
                d.year != before.year -> d.year.toString()
                d.month != before.month -> d.month.getDisplayName(TextStyle.SHORT, locale)
                else -> ""
            }
            if (head.isNotEmpty() && c > 0) label(head, x, area.top + s * 0.7f, size, faint, s * 2, align = Paint.Align.LEFT)
            for (r in 0 until 7) {
                val day = start + r
                if (day > today) break
                square(day, RectF(x + dp, area.top + s * (r + 1) + dp, x + s - dp, area.top + s * (r + 2) - dp), size)
            }
        }
    }

    private fun square(day: Long, box: RectF, size: Float) {
        val v = habit.on(day)
        val met = if (habit.atMost) v / 1000.0 <= habit.target else v / 1000.0 >= habit.target
        val c = when {
            v == HabitData.SKIP -> mix(muted, color, 0.2f)
            v == HabitData.UNKNOWN -> muted
            habit.numerical -> if (met) color else mix(muted, faint, 0.45f)
            v == HabitData.YES -> color
            v == HabitData.AUTO -> mix(muted, color, 0.45f)
            else -> muted
        }
        fill.color = c
        val r = box.width() * 0.2f
        canvas.drawRoundRect(box, r, r, fill)
        if (v == HabitData.SKIP) {
            canvas.save()
            canvas.clipRect(box)
            stroke.color = mix(muted, color, 0.6f)
            stroke.strokeWidth = dp
            var x = box.left - box.height()
            while (x < box.right) {
                canvas.drawLine(x, box.bottom, x + box.height(), box.top, stroke)
                x += 5 * dp
            }
            canvas.restore()
        }
        label(date(day).dayOfMonth.toString(), box.centerX(), box.centerY() + size * 0.36f, size, on(c), box.width())
    }

    private fun score(area: RectF) {
        val size = min(10 * dp, area.height() * 0.1f)
        val bottom = area.bottom - size * 2.8f
        val right = area.right - size * 3
        val step = 34 * dp
        stroke.color = grid
        stroke.strokeWidth = dp
        for (i in 0..4) {
            val y = area.top + size * 0.4f + (bottom - area.top - size * 0.4f) * i / 4
            canvas.drawLine(area.left, y, right, y, stroke)
            label("${100 - 25 * i}%", area.right, y + size * 0.35f, size, faint, size * 3, align = Paint.Align.RIGHT)
        }
        val top = area.top + size * 0.4f
        val bucket = snapshot.scoreBucket
        val count = max(1, ((right - area.left) / step).toInt())
        val values = habit.scoresBy(bucket, today, snapshot.firstWeekday).take(count)
        fun x(i: Int) = right - step * (i + 0.5f)
        fun y(v: Double) = bottom - ((bottom - top) * v).toFloat()
        stroke.color = color
        stroke.strokeWidth = 3 * dp
        val path = Path()
        values.forEachIndexed { i, (_, v) -> if (i == 0) path.moveTo(x(i), y(v)) else path.lineTo(x(i), y(v)) }
        canvas.drawPath(path, stroke)
        values.forEachIndexed { i, (start, v) ->
            fill.color = color
            canvas.drawCircle(x(i), y(v), 4 * dp, fill)
            fill.color = card
            canvas.drawCircle(x(i), y(v), 2 * dp, fill)
            val d = date(start)
            val older = values.getOrNull(i + 1)?.let { date(it.first) }
            val month = d.month.getDisplayName(TextStyle.SHORT, locale)
            val small = bucket == HabitData.Bucket.DAY || bucket == HabitData.Bucket.WEEK
            val (a, b) = when {
                bucket == HabitData.Bucket.YEAR -> d.year.toString() to ""
                small -> d.dayOfMonth.toString() to (if (older?.month == d.month) "" else month)
                else -> month to (if (older?.year == d.year) "" else d.year.toString())
            }
            label(a, x(i), bottom + size * 1.3f, size, faint, step)
            label(b, x(i), bottom + size * 2.5f, size, faint, step)
        }
    }

    private fun streaks(area: RectF) {
        val row = 20 * dp
        val count = max(1, (area.height() / row).toInt())
        val best = habit.bestStreaks(today, min(10, count))
        val longest = best.maxOfOrNull { it.length } ?: return
        val size = 10 * dp
        val format = DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(locale)
        text.textSize = size
        val dates = if (area.width() > 220 * dp) text.measureText(date(today).format(format)) * 1.25f else 0f
        val room = area.width() - 2 * dates
        best.forEachIndexed { i, s ->
            val y = area.top + row * i
            val share = s.length.toFloat() / longest
            val width = max(24 * dp, room * share)
            val box = RectF(area.centerX() - width / 2, y + 2 * dp, area.centerX() + width / 2, y + row - 2 * dp)
            val c = mix(muted, color, 0.35f + 0.65f * share)
            fill.color = c
            canvas.drawRoundRect(box, 5 * dp, 5 * dp, fill)
            val base = box.centerY() + size * 0.36f
            label(s.length.toString(), area.centerX(), base, size, on(c), width, bold = true)
            if (dates > 0) {
                label(date(s.start).format(format), area.left, base, size, faint, dates, align = Paint.Align.LEFT)
                label(date(s.end).format(format), area.right, base, size, faint, dates, align = Paint.Align.RIGHT)
            }
        }
    }

    private fun frequency(area: RectF) {
        val row = area.height() / 8.6f
        val size = min(10 * dp, row * 0.6f)
        val names = size * 3
        val right = area.right - names
        val column = max(row, size * 2.8f)
        val count = max(1, ((right - area.left) / column).toInt())
        val values = habit.frequency()
        val most = max(1.0, values.values.maxOfOrNull { it.max() } ?: 1.0)
        val first = snapshot.firstWeekday
        stroke.color = grid
        stroke.strokeWidth = dp
        for (r in 0..7) {
            val y = area.top + row * r
            canvas.drawLine(area.left, y, right, y, stroke)
            if (r < 7) label(weekday((first + r - 1) % 7 + 1), area.right, y + row / 2 + size * 0.36f, size, faint, names, align = Paint.Align.RIGHT)
        }
        val thisMonth = date(today).withDayOfMonth(1)
        for (c in 0 until count) {
            val month = thisMonth.minusMonths(c.toLong())
            val x = right - column * (c + 0.5f)
            label(month.month.getDisplayName(TextStyle.SHORT, locale), x, area.top + row * 7 + size * 1.2f, size, faint, column)
            if (month.monthValue == 1) label(month.year.toString(), x, area.top + row * 7 + size * 2.3f, size, faint, column)
            val v = values[month.toEpochDay()] ?: continue
            for (r in 0 until 7) {
                val day = (first + r - 1) % 7
                val possible = (0 until month.lengthOfMonth())
                    .count { month.plusDays(it.toLong()).dayOfWeek.value - 1 == day }
                val share = (v[day] / if (habit.numerical) most else possible.toDouble()).toFloat().coerceIn(0f, 1f)
                if (share <= 0) continue
                fill.color = mix(grid, color, 0.4f + 0.6f * share)
                canvas.drawCircle(x, area.top + row * (r + 0.5f), max(1.5f * dp, row * 0.36f * share), fill)
            }
        }
    }

    private fun target(area: RectF) {
        val rows = habit.targets(today, snapshot.firstWeekday)
        val row = min(28 * dp, area.height() / rows.size)
        val size = min(11 * dp, row * 0.55f)
        val names = size * 4.2f
        val numbers = size * 6.4f
        rows.forEachIndexed { i, r ->
            val y = area.top + row * (i + 0.5f)
            val base = y + size * 0.36f
            val name = r.bucket.name.lowercase().replaceFirstChar { it.uppercase() }
            label(if (r.bucket == HabitData.Bucket.DAY) "Today" else name, area.left, base, size, faint, names, align = Paint.Align.LEFT)
            label("${short(r.value)} / ${short(r.target)}", area.right, base, size, strong, numbers, bold = true, align = Paint.Align.RIGHT)
            val bar = RectF(area.left + names, y - row * 0.2f, area.right - numbers, y + row * 0.2f)
            if (bar.width() < 4 * dp) return@forEachIndexed
            val radius = bar.height() / 2
            fill.color = muted
            canvas.drawRoundRect(bar, radius, radius, fill)
            val share = if (r.target <= 0) 1.0 else (r.value / r.target).coerceIn(0.0, 1.0)
            if (share > 0) {
                canvas.save()
                canvas.clipPath(Path().apply { addRoundRect(bar, radius, radius, Path.Direction.CW) })
                fill.color = color
                canvas.drawRect(bar.left, bar.top, bar.left + bar.width() * share.toFloat(), bar.bottom, fill)
                canvas.restore()
            }
        }
    }

    private fun short(v: Double): String {
        fun f(digits: Int, x: Double) = String.format(Locale.US, "%.${digits}f", x)
        fun trim(s: String) = if ('.' in s) s.trimEnd('0').trimEnd('.') else s
        return when {
            v >= 1e9 -> f(1, v / 1e9) + "G"
            v >= 1e6 -> f(1, v / 1e6) + "M"
            v >= 1e5 -> f(0, v / 1e3) + "k"
            v >= 1e3 -> f(1, v / 1e3) + "k"
            v >= 1e2 -> f(0, v)
            v >= 1e1 -> trim(f(1, v))
            else -> trim(f(2, v))
        }
    }
}

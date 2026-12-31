// The charts are drawn as in Loop Habit Tracker 2.3.1
// (https://github.com/iSoron/uhabits), copyright (C) Alinson Santos Xavier and
// contributors, GPL-3.0-or-later.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/features/habits/domain/habit.dart';
import 'package:opennutritracker/features/habits/domain/habit_engine.dart';
import 'package:opennutritracker/features/habits/domain/habit_summary.dart';
import 'package:opennutritracker/features/habits/presentation/habit_style.dart';
import 'package:opennutritracker/features/habits/presentation/loop_theme.dart';

/// What every chart is drawn with. Compared whole to know when to draw again.
@immutable
class ChartInk {
  final Color color;
  final LoopColors colors;
  final String locale;

  /// 1 for text at its usual size.
  final double scale;

  const ChartInk(this.color, this.colors, this.locale, this.scale);

  factory ChartInk.of(BuildContext context, Color color) => ChartInk(
    color,
    LoopColors.of(context),
    Localizations.localeOf(context).toString(),
    spOf(context, 10) / 10,
  );

  double get tiny => 10 * scale;

  String month(Day d) => _formats('MMM').format(dateOf(d));
  String weekday(Day d) => _formats('E').format(dateOf(d));
  String full(Day d) =>
      _kept['full $locale']?.format(dateOf(d)) ??
      (_kept['full $locale'] = DateFormat.yMMMd(locale)).format(dateOf(d));

  static final _kept = <String, DateFormat>{};
  DateFormat _formats(String p) =>
      _kept['$p $locale'] ??= DateFormat(p, locale);

  TextPainter text(String s, {double? size, Color? ink}) =>
      TextInk.lay(s, size ?? tiny, ink ?? colors.contrast60);

  @override
  bool operator ==(Object other) =>
      other is ChartInk &&
      other.color == color &&
      other.colors == colors &&
      other.locale == locale &&
      other.scale == scale;

  @override
  int get hashCode => Object.hash(color, colors, locale, scale);
}

typedef ChartPaint = void Function(Canvas canvas, Size size, int offset);

/// A chart dragged back in time, a whole column at a step, as in Loop. Only
/// what can be seen is drawn.
class ScrollChart extends StatefulWidget {
  final double height;
  final double Function(double width) column;

  /// How many columns there are to go back through.
  final int length;
  final ChartPaint paint;

  /// Equal when nothing needs drawing again.
  final Object identity;
  final String label;
  final void Function(Offset at, Size size, int offset, bool long)? onTap;

  const ScrollChart({
    super.key,
    required this.height,
    required this.column,
    required this.length,
    required this.paint,
    required this.identity,
    required this.label,
    this.onTap,
  });

  @override
  State<ScrollChart> createState() => _ScrollChartState();
}

class _ScrollChartState extends State<ScrollChart>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fling;

  @override
  void initState() {
    super.initState();
    _fling = AnimationController.unbounded(vsync: this)
      ..addListener(() => _moveTo(_fling.value));
  }

  final _offset = ValueNotifier(0);
  double _x = 0;
  double _column = 1;

  void _moveTo(double x) {
    final end = (widget.length - 1) * _column;
    _x = x.clamp(0, math.max(0, end));
    _offset.value = _x ~/ _column;
    if (_x != x) _fling.stop();
  }

  @override
  void dispose() {
    _fling.dispose();
    _offset.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = Size(constraints.maxWidth, widget.height);
      _column = math.max(1, widget.column(size.width));
      final onTap = widget.onTap;
      return Semantics(
        label: widget.label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) => _fling.stop(),
          onHorizontalDragUpdate: (d) => _moveTo(_x + d.delta.dx),
          onHorizontalDragEnd: (d) => _fling.animateWith(
            ClampingScrollSimulation(
              position: _x,
              velocity: d.velocity.pixelsPerSecond.dx / 2,
            ),
          ),
          onTapUp: onTap == null
              ? null
              : (d) => onTap(d.localPosition, size, _offset.value, false),
          onLongPressStart: onTap == null
              ? null
              : (d) => onTap(d.localPosition, size, _offset.value, true),
          child: RepaintBoundary(
            child: CustomPaint(
              size: size,
              painter: _ChartPainter(widget.paint, _offset, widget.identity),
            ),
          ),
        ),
      );
    },
  );
}

class _ChartPainter extends CustomPainter {
  final ChartPaint draw;
  final ValueNotifier<int> offset;
  final Object identity;

  _ChartPainter(this.draw, this.offset, this.identity) : super(repaint: offset);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    draw(canvas, size, offset.value);
  }

  @override
  bool shouldRepaint(_ChartPainter old) => old.identity != identity;
}

double _widestMonth(ChartInk ink) {
  var widest = 0.0;
  for (var m = 1; m <= 12; m++) {
    widest = math.max(
      widest,
      ink.text(ink.month(dayOf(DateTime(2024, m)))).width,
    );
  }
  return widest;
}

double _yearWidth(ChartInk ink) => ink.text('2000').width;

void _hline(Canvas canvas, double width, double y, Color color, double w) =>
    canvas.drawLine(
      Offset(0, y),
      Offset(width, y),
      Paint()
        ..color = color
        ..strokeWidth = w,
    );

/// The score over time, as a line.
class ScoreChart extends StatelessWidget {
  final List<BucketValue> values;
  final Bucket bucket;
  final Color color;

  const ScoreChart({
    super.key,
    required this.values,
    required this.bucket,
    required this.color,
  });

  static const _height = 220.0;

  @override
  Widget build(BuildContext context) {
    final ink = ChartInk.of(context, color);
    final em = ink.tiny * 1.17;
    final base = ((_height - 3 * em - em) / 8).floorToDouble();
    final least = math.max(
      math.max(base, _widestMonth(ink) * 1.5),
      _yearWidth(ink) * 1.25,
    );
    // The percentages have the left edge to themselves.
    final gutter = ink.text('100%').width + 0.5 * em;
    double column(double width) =>
        (width - gutter) / math.max(1, (width - gutter) ~/ least);
    return ScrollChart(
      height: _height,
      length: values.length,
      column: column,
      identity: (values, bucket, ink),
      label: values.isEmpty
          ? 'Score'
          : 'Score, ${(values.first.value * 100).round()}%',
      paint: (canvas, size, offset) =>
          _paint(
            canvas,
            size,
            offset,
            ink,
            em,
            base,
            column(size.width),
            gutter,
          ),
    );
  }

  void _paint(
    Canvas canvas,
    Size size,
    int offset,
    ChartInk ink,
    double em,
    double base,
    double column,
    double gutter,
  ) {
    final c = ink.colors;
    final plot = base * 8;
    for (var i = 0; i < 5; i++) {
      final y = em + plot * i / 5;
      _hline(canvas, size.width, y, c.contrast20, 1);
      ink
          .text('${100 - i * 20}%')
          .paint(canvas, Offset(0.5 * em, y + 0.15 * em));
    }
    _hline(canvas, size.width, em + plot, c.contrast20, 1);

    final n = ((size.width - gutter) / column).round();
    final line = Paint()
      ..color = ink.color
      ..strokeWidth = base * 0.1
      ..isAntiAlias = true;
    final clear = Paint()..color = c.card;
    final dot = Paint()..color = ink.color;
    void marker(Offset at) {
      canvas
        ..drawCircle(at, base * 0.275, clear)
        ..drawCircle(at, base * 0.175, dot);
    }

    Offset? before;
    var lastMonth = '';
    var lastYear = 0;
    for (var k = 0; k < n; k++) {
      final i = n - k - 1 + offset;
      if (i >= values.length) continue;
      final v = values[i];
      final at = Offset(
        gutter + k * column + column / 2,
        em + plot - (plot * v.value).floorToDouble(),
      );
      if (before != null) {
        canvas.drawLine(before, at, line);
        marker(before);
      }
      if (k == n - 1) marker(at);
      before = at;

      final date = dateOf(v.start);
      if (date.year != lastYear) {
        lastYear = date.year;
        lastMonth = '';
        TextInk.centred(
          canvas,
          ink.text('${date.year}'),
          Offset(at.dx, em + plot + em * (bucket == Bucket.year ? 0.85 : 1.9)),
        );
      }
      if (bucket != Bucket.year) {
        final month = ink.month(v.start);
        final text = month != lastMonth ? month : '${date.day}';
        lastMonth = month;
        TextInk.centred(
          canvas,
          ink.text(text),
          Offset(at.dx, em + plot + em * 0.85),
        );
      }
    }
  }
}

/// What each week, month and so on adds up to, as bars.
class BarChart extends StatelessWidget {
  final List<BucketValue> values;
  final Bucket bucket;
  final Color color;

  const BarChart({
    super.key,
    required this.values,
    required this.bucket,
    required this.color,
  });

  static const _bar = 12.0;

  @override
  Widget build(BuildContext context) {
    final ink = ChartInk.of(context, color);
    // Wide enough for the widest number, year or month to stand clear.
    var widest = math.max(_yearWidth(ink), _widestMonth(ink));
    for (final v in values) {
      if (v.value > 0) {
        widest = math.max(widest, ink.text(shortNumber(v.value)).width);
      }
    }
    final group = math.max(26.0 * ink.scale, widest + 5);
    return ScrollChart(
      height: 220,
      length: values.length,
      column: (_) => group,
      identity: (values, bucket, ink),
      label: values.isEmpty
          ? 'History'
          : 'History, ${shortNumber(values.first.value)}',
      paint: (canvas, size, offset) => _paint(canvas, size, offset, ink, group),
    );
  }

  void _paint(
    Canvas canvas,
    Size size,
    int offset,
    ChartInk ink,
    double group,
  ) {
    final c = ink.colors;
    final n = size.width ~/ group;
    final left = (size.width - n * group) / 2;
    final top = ink.tiny * 1.6 + 4;
    final plot = size.height - ink.tiny * 3.1 - 9 - top;
    final most = values.fold(1.0, (m, v) => math.max(m, v.value));
    for (var k = 1; k < 6; k++) {
      _hline(canvas, size.width, top + plot * (1 - k / 5), c.contrast20, 0.5);
    }
    final y = top + plot;
    _hline(canvas, size.width, y, c.contrast20, 0.5);
    final fill = Paint()..color = ink.color;
    var lastMonth = -1;
    var lastYear = -1;
    for (var k = 0; k < n; k++) {
      final i = n - k - 1 + offset;
      if (i >= values.length) continue;
      final v = values[i];
      final x = left + k * group + group / 2;
      if (v.value > 0) {
        final h = (plot * v.value / most).roundToDouble();
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTWH(x - _bar / 2, y - h, _bar, h),
            topLeft: const Radius.circular(2),
            topRight: const Radius.circular(2),
          ),
          fill,
        );
        final number = ink.text(shortNumber(v.value), ink: ink.color);
        final at = Offset(x, y - h - ink.tiny * 0.8);
        // No line through the number.
        canvas.drawRect(
          Rect.fromCenter(
            center: at,
            width: number.width + 4,
            height: ink.tiny * 1.1,
          ),
          Paint()..color = c.card,
        );
        TextInk.centred(canvas, number, at);
      }
      final date = dateOf(v.start);
      void under(String s, double lines) =>
          TextInk.centred(canvas, ink.text(s), Offset(x, y + ink.tiny * lines));
      if (bucket == Bucket.year) {
        under('${date.year}', 1);
      } else {
        under(date.month != lastMonth ? ink.month(v.start) : '${date.day}', 1);
        if (date.year != lastYear) under('${date.year}', 2.3);
      }
      lastMonth = date.month;
      lastYear = date.year;
    }
  }
}

/// Squares for days in columns for weeks, newest at the right.
class HabitCalendar extends StatelessWidget {
  final Habit habit;
  final Day today;
  final int firstWeekday;
  final double height;
  final double padding;

  /// Null where the days are only to look at.
  final void Function(Day day, {bool long})? onDay;

  const HabitCalendar({
    super.key,
    required this.habit,
    required this.today,
    required this.firstWeekday,
    this.height = 160,
    this.padding = 0,
    this.onDay,
  });

  double get _square => ((height - 2 * padding) / 8).roundToDouble();

  double _size(ChartInk ink) =>
      math.min(14, height * 0.06) * math.min(ink.scale, 1.2);

  double _names(ChartInk ink) {
    var widest = 0.0;
    for (var i = 0; i < 7; i++) {
      widest = math.max(
        widest,
        ink.text(ink.weekday(i), size: _size(ink)).width,
      );
    }
    return widest + _square * 0.15;
  }

  int _columns(ChartInk ink, double width) =>
      math.max(1, (width - 2 * padding - _names(ink)) ~/ _square);

  Day _topLeft(int columns, int offset) =>
      startOf(Bucket.week, today, firstWeekday) - 7 * (columns - 1 + offset);

  @override
  Widget build(BuildContext context) {
    final ink = ChartInk.of(context, habitColor(context, habit.color));
    final onDay = this.onDay;
    return ScrollChart(
      height: height,
      length: 10000,
      column: (_) => _square,
      identity: (habit, today, firstWeekday, ink),
      label: 'Calendar',
      onTap: onDay == null
          ? null
          : (at, size, offset, long) {
              final columns = _columns(ink, size.width);
              final column = (at.dx - padding) / _square;
              final row = ((at.dy - padding) / _square).floor();
              if (column < 0 || column >= columns || row < 1 || row > 7) return;
              final day =
                  _topLeft(columns, offset) + column.floor() * 7 + row - 1;
              if (day <= today) onDay(day, long: long);
            },
      paint: (canvas, size, offset) => _paint(canvas, size, offset, ink),
    );
  }

  void _paint(Canvas canvas, Size size, int offset, ChartInk ink) {
    final c = ink.colors;
    final s = _square;
    final text = _size(ink);
    final columns = _columns(ink, size.width);
    final first = _topLeft(columns, offset);
    final computed = habit.stats(today).computed;
    var lastMonth = '';
    var lastYear = '';
    var overflow = 0.0;
    for (var col = 0; col < columns; col++) {
      final top = first + 7 * col;
      final x = padding + col * s;
      final month = ink.month(top);
      final year = '${dateOf(top).year}';
      var head = '';
      if (month != lastMonth) {
        head = lastMonth = month;
      } else if (year != lastYear) {
        head = lastYear = year;
      }
      final laid = ink.text(head, size: text);
      if (head.isNotEmpty) {
        laid.paint(
          canvas,
          Offset(x + overflow, padding + s / 2 - laid.height / 2),
        );
      }
      overflow = math.max(0, overflow + laid.width + 0.4 * s - s);
      for (var row = 0; row < 7; row++) {
        final day = top + row;
        if (day > today) break;
        _drawSquare(
          canvas,
          Rect.fromLTWH(x, padding + (row + 1) * s, s - 1, s - 1),
          ink,
          text,
          day,
          computed[day],
        );
      }
    }
    for (var row = 0; row < 7; row++) {
      final name = ink.text(ink.weekday(first + row), size: text);
      name.paint(
        canvas,
        Offset(
          padding + columns * s + s * 0.15,
          padding + s * (row + 1) + s / 2 - name.height / 2,
        ),
      );
    }
    // What is behind the sheet shows through nowhere.
    assert(c.card.a == 1);
  }

  void _drawSquare(
    Canvas canvas,
    Rect box,
    ChartInk ink,
    double size,
    Day day,
    HabitEntry? entry,
  ) {
    final c = ink.colors;
    final kind = squareOf(habit, entry, day);
    final fill = switch (kind) {
      Square.on => ink.color,
      Square.off => c.contrast20,
      Square.grey => c.contrast60,
      Square.dimmed || Square.hatched => Color.lerp(ink.color, c.card, 0.5)!,
    };
    final rounded = RRect.fromRectAndRadius(
      box,
      Radius.circular(box.width * 0.15),
    );
    canvas.drawRRect(rounded, Paint()..color = fill);
    if (kind == Square.hatched) {
      canvas
        ..save()
        ..clipRRect(rounded);
      final line = Paint()
        ..color = c.card
        ..strokeWidth = 0.75;
      for (var i = 0; i < 10; i++) {
        final k = box.width * (0.1 + 0.2 * i);
        canvas.drawLine(
          box.topLeft + Offset(k, 0),
          box.topLeft + Offset(0, k),
          line,
        );
      }
      canvas.restore();
    }
    TextInk.centred(
      canvas,
      ink.text('${dateOf(day).day}', size: size, ink: c.inkOn(fill)),
      box.center,
    );
    if (entry != null && entry.notes.trim().isNotEmpty) {
      canvas.drawCircle(
        Offset(box.right - box.width / 5, box.top + box.width / 5),
        box.width / 12,
        Paint()
          ..color = kind == Square.on || kind == Square.grey
              ? c.contrast20
              : ink.color,
      );
    }
  }
}

/// How often, by weekday, in each month: bigger dots are more often.
class FrequencyChart extends StatelessWidget {
  final Map<Day, List<double>> frequency;
  final bool numerical;
  final Day today;
  final int firstWeekday;
  final Color color;

  const FrequencyChart({
    super.key,
    required this.frequency,
    required this.numerical,
    required this.today,
    required this.firstWeekday,
    required this.color,
  });

  static const _base = 25.0;

  @override
  Widget build(BuildContext context) {
    final ink = ChartInk.of(context, color);
    final column = math.max(
      math.max(_base, _widestMonth(ink) * 1.2),
      _yearWidth(ink) * 1.2,
    );
    final now = dateOf(today);
    final oldest = dateOf(frequency.keys.fold(today, math.min));
    final months = (now.year - oldest.year) * 12 + now.month - oldest.month + 1;
    return ScrollChart(
      height: 7 * _base + math.max(25, ink.tiny * 2.8),
      length: months,
      column: (_) => column,
      identity: (frequency, today, firstWeekday, ink),
      label: 'Frequency by weekday',
      paint: (canvas, size, offset) =>
          _paint(canvas, size, offset, ink, column),
    );
  }

  void _paint(
    Canvas canvas,
    Size size,
    int offset,
    ChartInk ink,
    double column,
  ) {
    final c = ink.colors;
    final n = size.width ~/ column;
    final width = n * column;
    final start = startOf(Bucket.week, today, firstWeekday);
    for (var r = 0; r < 7; r++) {
      _hline(canvas, width, r * _base, c.contrast20, 1);
      final name = ink.text(ink.weekday(start + r));
      name.paint(
        canvas,
        Offset(width - column, r * _base + (_base - name.height) / 2),
      );
    }
    _hline(canvas, width, 7 * _base, c.contrast20, 1);

    final most = frequency.values
        .expand((v) => v)
        .fold(1.0, (a, b) => math.max(a, b));
    final shades = [
      c.contrast20,
      Color.lerp(c.contrast20, ink.color, 0.34)!,
      Color.lerp(c.contrast20, ink.color, 0.67)!,
      ink.color,
    ];
    final now = dateOf(today);
    for (var i = 0; i < n - 1; i++) {
      final date = DateTime(now.year, now.month - (n - 2) - offset + i);
      final month = dayOf(date);
      final x = i * column + column / 2;
      final values = frequency[month];
      if (values != null) {
        final possible = weekdaysIn(month);
        for (var r = 0; r < 7; r++) {
          final w = (firstWeekday - 1 + r) % 7;
          final share = values[w] / (numerical ? most : possible[w]);
          if (share <= 0) continue;
          canvas.drawCircle(
            Offset(x, r * _base + _base / 2),
            _base * 0.3 * math.min(1, share),
            Paint()..color = shades[(3 * share).round().clamp(0, 3)],
          );
        }
      }
      TextInk.centred(
        canvas,
        ink.text(ink.month(month)),
        Offset(x, 7 * _base + ink.tiny * 0.8),
      );
      // Under the first month, unless its January is next to it.
      if (date.month == 1 || i == 0 && date.month != 12) {
        TextInk.centred(
          canvas,
          ink.text('${date.year}'),
          Offset(x, 7 * _base + ink.tiny * 1.9),
        );
      }
    }
  }
}

/// The best streaks, as bars with their dates either side.
class StreakChart extends StatelessWidget {
  final List<HabitStreak> streaks;
  final Color color;

  const StreakChart({super.key, required this.streaks, required this.color});

  @override
  Widget build(BuildContext context) {
    final ink = ChartInk.of(context, color);
    final row = 20.0 * ink.scale;
    return Semantics(
      label: streaks
          .map((s) => '${s.length} days from ${ink.full(s.start)}')
          .join(', '),
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size(double.infinity, row * streaks.length),
          painter: _StillPainter((
            streaks,
            ink,
          ), (canvas, size) => _paint(canvas, size, ink, row)),
        ),
      ),
    );
  }

  void _paint(Canvas canvas, Size size, ChartInk ink, double row) {
    final c = ink.colors;
    final longest = streaks.fold(1, (m, s) => math.max(m, s.length));
    var labels = 0.0;
    for (final s in streaks) {
      labels = math.max(labels, ink.text(ink.full(s.start)).width);
      labels = math.max(labels, ink.text(ink.full(s.end)).width);
    }
    final shown = size.width - 2 * labels >= size.width * 0.25;
    if (!shown) labels = 0;
    final margin = 0.5 * ink.tiny;
    for (final (i, s) in streaks.indexed) {
      final share = s.length / longest;
      final fill = share >= 1
          ? ink.color
          : share >= 0.8
          ? ink.color.withValues(alpha: 192 / 255)
          : share >= 0.5
          ? ink.color.withValues(alpha: 96 / 255)
          : c.contrast20;
      final number = ink.text(
        '${s.length}',
        ink: c.inkOn(Color.alphaBlend(fill, c.card)),
      );
      final room = size.width - 2 * labels - (shown ? 2 * margin : 0);
      final bar = math.max(room * share, number.width + ink.tiny);
      final middle = (i + 0.5) * row;
      final gap = (size.width - bar) / 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(gap, i * row + row * 0.05, bar, row * 0.9),
          const Radius.circular(2),
        ),
        Paint()..color = fill,
      );
      TextInk.centred(canvas, number, Offset(size.width / 2, middle));
      if (!shown) continue;
      final from = ink.text(ink.full(s.start));
      from.paint(
        canvas,
        Offset(gap - margin - from.width, middle - from.height / 2),
      );
      final to = ink.text(ink.full(s.end));
      to.paint(
        canvas,
        Offset(size.width - gap + margin, middle - to.height / 2),
      );
    }
  }
}

class _StillPainter extends CustomPainter {
  final Object identity;
  final void Function(Canvas, Size) draw;

  const _StillPainter(this.identity, this.draw);

  @override
  void paint(Canvas canvas, Size size) => draw(canvas, size);

  @override
  bool shouldRepaint(_StillPainter old) => old.identity != identity;
}

String bucketName(Bucket b) => switch (b) {
  Bucket.day => 'Day',
  Bucket.week => 'Week',
  Bucket.month => 'Month',
  Bucket.quarter => 'Quarter',
  Bucket.year => 'Year',
};

/// How far along each target is: what is done, and what is left.
class TargetChart extends StatelessWidget {
  final List<TargetProgress> rows;
  final Color color;

  const TargetChart({super.key, required this.rows, required this.color});

  static String _name(Bucket b) => b == Bucket.day ? 'Today' : bucketName(b);

  @override
  Widget build(BuildContext context) {
    final ink = ChartInk.of(context, color);
    final row = 20.0 * ink.scale;
    return Semantics(
      label: [
        for (final r in rows)
          '${_name(r.bucket)} ${shortNumber(r.value)} of '
              '${shortNumber(r.target)}',
      ].join(', '),
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size(double.infinity, row * rows.length),
          painter: _StillPainter((
            rows,
            ink,
          ), (canvas, size) => _paint(canvas, size, ink, row)),
        ),
      ),
    );
  }

  void _paint(Canvas canvas, Size size, ChartInk ink, double row) {
    final c = ink.colors;
    final names = [for (final r in rows) ink.text(_name(r.bucket))];
    final widest = names.fold(0.0, (m, t) => math.max(m, t.width));
    final left = widest + 12;
    const round = Radius.circular(2);
    for (final (i, r) in rows.indexed) {
      final middle = (i + 0.5) * row;
      names[i].paint(
        canvas,
        Offset(4 + widest - names[i].width, middle - names[i].height / 2),
      );
      final box = Rect.fromLTRB(
        left,
        i * row + row * 0.05,
        size.width - 4,
        (i + 1) * row - row * 0.05,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(box, round),
        Paint()..color = c.contrast20,
      );
      final share = r.target > 0 ? (r.value / r.target).clamp(0.0, 1.0) : 1.0;
      var done = share * box.width;
      if (done > 0) done = math.max(4, done);
      if (done > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(box.left, box.top, done, box.height),
            round,
          ),
          Paint()..color = ink.color,
        );
      }
      final value = ink.text(
        shortNumber(r.value),
        ink: c.inkOn(ink.color),
      );
      if (done > value.width + 8) {
        TextInk.centred(canvas, value, Offset(box.left + done / 2, middle));
      }
      final rest = box.width - done;
      final left0 = ink.text(
        shortNumber(math.max(0, r.target - r.value)),
        ink: c.inkOn(c.contrast20),
      );
      if (rest > left0.width + 8) {
        TextInk.centred(
          canvas,
          left0,
          Offset(box.left + done + rest / 2, middle),
        );
      }
    }
  }
}

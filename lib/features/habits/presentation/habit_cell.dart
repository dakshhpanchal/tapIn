// Drawn as in Loop Habit Tracker 2.3.1
// (https://github.com/iSoron/uhabits), GPL-3.0-or-later.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/features/habits/domain/habit.dart';
import 'package:opennutritracker/features/habits/presentation/habit_style.dart';
import 'package:opennutritracker/features/habits/presentation/loop_theme.dart';

/// Width and height of a day's cell.
const habitCell = 48.0;

/// How wide a day is: a little less, which leaves the names more room.
const habitCellWidth = 44.0;

/// Gives the row whose whole width a touch on a cell ripples through.
class RippleRow extends StatefulWidget {
  final Widget child;

  const RippleRow({super.key, required this.child});

  @override
  State<RippleRow> createState() => RippleRowState();
}

class RippleRowState extends State<RippleRow> {
  RenderBox? get box => context.findRenderObject() as RenderBox?;

  @override
  Widget build(BuildContext context) => widget.child;
}

/// An [InkWell] that ripples through all of its [RippleRow], from the finger.
class RowInk extends StatelessWidget {
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool excludeFromSemantics;
  final Widget child;

  const RowInk({
    super.key,
    this.onTap,
    this.onLongPress,
    this.excludeFromSemantics = false,
    required this.child,
  });

  @override
  Widget build(BuildContext context) => _RowInk(
    row: context.findAncestorStateOfType<RippleRowState>(),
    onTap: onTap,
    onLongPress: onLongPress,
    excludeFromSemantics: excludeFromSemantics,
    child: child,
  );
}

class _RowInk extends InkWell {
  final RippleRowState? row;

  const _RowInk({
    required this.row,
    super.onTap,
    super.onLongPress,
    super.excludeFromSemantics,
    super.child,
  });

  @override
  RectCallback? getRectCallback(RenderBox referenceBox) {
    final box = row?.box;
    if (box == null) return null;
    return () =>
        referenceBox.globalToLocal(box.localToGlobal(Offset.zero)) & box.size;
  }
}

/// One day of one habit.
class HabitCell extends StatelessWidget {
  final Habit habit;
  final HabitEntry entry;
  final Day day;
  final Color color;
  final bool questionMarks;

  /// The day it is, which is not missed yet.
  final Day today;
  final void Function(Offset at, {bool long}) onTap;

  const HabitCell({
    super.key,
    required this.habit,
    required this.entry,
    required this.day,
    required this.color,
    required this.questionMarks,
    required this.today,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    Offset centre() {
      final box = context.findRenderObject()! as RenderBox;
      return box.localToGlobal(box.size.center(Offset.zero));
    }

    final locale = Localizations.localeOf(context).toString();
    return Semantics(
      button: true,
      label: '${habit.name}, ${DateFormat.MMMEd(locale).format(dateOf(day))}',
      value: spoken,
      excludeSemantics: true,
      onTap: () => onTap(centre()),
      onLongPress: () => onTap(centre(), long: true),
      child: RowInk(
        excludeFromSemantics: true,
        onTap: () => onTap(centre()),
        onLongPress: () => onTap(centre(), long: true),
        child: CustomPaint(
          size: const Size(habitCellWidth, habitCell),
          painter: _CellPainter(
            day: day,
            habit: habit,
            entry: entry,
            color: color,
            questionMarks: questionMarks,
            missed: habit.missedOn(day, today),
            colors: LoopColors.of(context),
            scale: spOf(context, 10) / 10,
          ),
        ),
      ),
    );
  }

  String get spoken {
    final value = entry.value;
    if (value == EntryValue.skip) return 'Skipped';
    if (value == EntryValue.unknown) return 'Not entered';
    if (habit.isNumerical) return '${shortNumber(value / 1000)} ${habit.unit}';
    return switch (value) {
      EntryValue.yesManual => 'Yes',
      EntryValue.yesAuto => 'Not needed',
      _ => 'No',
    };
  }
}

class _CellPainter extends CustomPainter {
  final Habit habit;
  final HabitEntry entry;
  final Day day;
  final Color color;
  final bool questionMarks;
  final bool missed;
  final LoopColors colors;
  final double scale;

  const _CellPainter({
    required this.habit,
    required this.entry,
    required this.day,
    required this.color,
    required this.questionMarks,
    required this.missed,
    required this.colors,
    required this.scale,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.center(Offset.zero);
    habit.isNumerical ? _number(canvas, middle) : _mark(canvas, middle);
    if (entry.notes.trim().isNotEmpty) {
      canvas.drawCircle(Offset(size.width - 10, 10), 3, Paint()..color = color);
    }
  }

  void _glyph(
    Canvas canvas,
    Offset at,
    String glyph,
    double size,
    Color ink, {
    double? stroke,
  }) => TextInk.centred(
    canvas,
    TextInk.lay(
      glyph,
      size * scale,
      ink,
      family: HabitGlyph.family,
      weight: FontWeight.normal,
      stroke: stroke,
    ),
    at,
  );

  void _mark(Canvas canvas, Offset at) {
    switch (entry.value) {
      case EntryValue.yesManual:
        _glyph(canvas, at, HabitGlyph.check, 14, color);
      case EntryValue.yesAuto:
        // Covered by other days: the outline of a tick.
        _glyph(canvas, at, HabitGlyph.check, 13, color, stroke: 1.9);
        _glyph(canvas, at, HabitGlyph.check, 13, colors.card);
      case EntryValue.skip:
        _glyph(canvas, at, HabitGlyph.skip, 14, color);
      case EntryValue.no:
        _glyph(
          canvas,
          at,
          HabitGlyph.times,
          14,
          questionMarks ? colors.contrast60 : colors.contrast40,
        );
      default:
        if (questionMarks) {
          _glyph(canvas, at, HabitGlyph.question, 12, colors.contrast40);
        } else if (missed) {
          _glyph(canvas, at, HabitGlyph.times, 14, colors.contrast40);
        } else {
          // Nothing yet, and nothing wrong: an empty ring to tap.
          canvas.drawCircle(
            at,
            7 * scale,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.5
              ..color = colors.contrast40,
          );
        }
    }
  }

  void _number(Canvas canvas, Offset at) {
    final known = entry.value >= 0;
    final value = entry.value / 1000;
    final threshold =
        habit.targetOn(day) / habit.frequencyOn(day).denominator;
    final reached = habit.targetType == TargetType.atLeast
        ? value >= threshold
        : value <= threshold;
    final ink = !known
        ? colors.contrast40
        : reached
        ? color
        : colors.contrast60;
    final hasUnit = habit.unit.trim().isNotEmpty;
    final top = hasUnit ? at - Offset(0, 6 * scale) : at;
    if (entry.value == EntryValue.skip) {
      _glyph(canvas, top, HabitGlyph.skip, 14, ink);
    } else if (!known && questionMarks) {
      _glyph(canvas, top, HabitGlyph.question, 12, ink);
    } else {
      _fit(canvas, top, known ? shortNumber(value) : '0', 14, ink, bold: true);
    }
    if (hasUnit) {
      var unit = habit.unit.trim();
      while (unit.length > 2 && _lay(unit, 12, ink).width > habitCellWidth * 0.9) {
        unit = '${unit.substring(0, unit.length - 2)}…';
      }
      TextInk.centred(canvas, _lay(unit, 12, ink), at + Offset(0, 8 * scale));
    }
  }

  TextPainter _lay(String s, double size, Color ink, {bool bold = false}) =>
      TextInk.lay(
        s,
        size * scale,
        ink,
        weight: bold ? FontWeight.w800 : FontWeight.w500,
      );

  void _fit(
    Canvas canvas,
    Offset at,
    String s,
    double size,
    Color ink, {
    bool bold = false,
  }) {
    var text = _lay(s, size, ink, bold: bold);
    if (text.width > habitCellWidth - 4) {
      text = _lay(s, size * (habitCellWidth - 4) / text.width, ink, bold: bold);
    }
    TextInk.centred(canvas, text, at);
  }

  @override
  bool shouldRepaint(_CellPainter old) =>
      old.entry != entry ||
      old.day != day ||
      old.color != color ||
      old.questionMarks != questionMarks ||
      old.missed != missed ||
      old.colors != colors ||
      old.scale != scale ||
      old.habit.unit != habit.unit ||
      old.habit.targetValue != habit.targetValue ||
      old.habit.targetType != habit.targetType ||
      old.habit.frequency != habit.frequency ||
      old.habit.pastGoals != habit.pastGoals;
}

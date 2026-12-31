// The popup follows Loop Habit Tracker 2.3.1
// (https://github.com/iSoron/uhabits), GPL-3.0-or-later.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/features/habits/domain/habit.dart';
import 'package:opennutritracker/features/habits/domain/habit_list_prefs.dart';
import 'package:opennutritracker/features/habits/presentation/habit_style.dart';
import 'package:opennutritracker/features/habits/presentation/loop_theme.dart';

/// Sets one day of a habit, with a note. Null when dismissed.
Future<HabitEntry?> showEntryDialog(
  BuildContext context, {
  required Habit habit,
  required Day day,
  required HabitEntry entry,
  required HabitListPrefs prefs,
}) => showDialog<HabitEntry>(
  context: context,
  barrierColor: const Color(0x99000000),
  animationStyle: const AnimationStyle(
    duration: Duration(milliseconds: 120),
    reverseDuration: Duration(milliseconds: 90),
  ),
  builder: (_) => LoopTheme(
    builder: (_) =>
        _EntryDialog(habit: habit, day: day, entry: entry, prefs: prefs),
  ),
);

class _EntryDialog extends StatefulWidget {
  final Habit habit;
  final Day day;
  final HabitEntry entry;
  final HabitListPrefs prefs;

  const _EntryDialog({
    required this.habit,
    required this.day,
    required this.entry,
    required this.prefs,
  });

  @override
  State<_EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends State<_EntryDialog> {
  late final _startNumber = _plain(widget.entry.value);
  late final _notes = TextEditingController(text: widget.entry.notes);
  late final _number = TextEditingController(text: _startNumber);

  static String _plain(int value) {
    if (value <= 0 || value == EntryValue.skip) return '0';
    final text = (value / 1000).toStringAsFixed(3);
    return text
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  @override
  void initState() {
    super.initState();
    _number.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _number.text.length,
    );
  }

  @override
  void dispose() {
    _notes.dispose();
    _number.dispose();
    super.dispose();
  }

  void _pop(int value) =>
      Navigator.of(context).pop(HabitEntry(value, _notes.text.trim()));

  /// Done on the note's keyboard: the value stays. A day the frequency covered
  /// is not a yes the user gave.
  void _keep() {
    if (!widget.habit.isNumerical) {
      _pop(
        widget.entry.value == EntryValue.yesAuto
            ? EntryValue.unknown
            : widget.entry.value,
      );
    } else if (_number.text == _startNumber) {
      _pop(widget.entry.value);
    } else {
      _saveNumber();
    }
  }

  void _saveNumber() {
    final text = _number.text.trim().replaceAll(',', '.');
    if (text.isEmpty) return _pop(EntryValue.unknown);
    final value = double.tryParse(text);
    if (value == null || !value.isFinite || value < 0) return;
    final thousandths = (value * 1000).round();
    // 0.003 would be taken for a skipped day.
    _pop(thousandths == EntryValue.skip ? 4 : thousandths);
  }

  @override
  Widget build(BuildContext context) {
    final c = LoopColors.of(context);
    final habit = widget.habit;
    final locale = Localizations.localeOf(context).toString();
    final size = spOf(context, 14);
    final wordSize = spOf(context, 12);
    final style = TextStyle(
      fontFamily: 'Nunito',
      color: c.contrast100,
      fontSize: size,
    );
    final plain = InputDecoration(
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      contentPadding: const EdgeInsets.all(4),
      isDense: true,
      hintStyle: style.copyWith(color: c.contrast60),
    );
    return Semantics(
      label:
          '${habit.name}, '
          '${DateFormat.yMMMEd(locale).format(dateOf(widget.day))}',
      explicitChildNodes: true,
      // Sizes are scaled here, as far as the fixed row allows.
      child: MediaQuery.withNoTextScaling(
        child: Dialog(
          insetPadding: const EdgeInsets.all(24),
          elevation: 8,
          clipBehavior: Clip.antiAlias,
          constraints: BoxConstraints(minWidth: 208, maxWidth: 208),
          shape: RoundedRectangleBorder(
            borderRadius: Dimens.borderRadiusM,
            side: BorderSide(color: c.contrast20),
          ),
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: Column(
                    children: [
                      for (final (line, lines) in [
                        (habit.name, 2),
                        (
                          DateFormat.MMMEd(
                            locale,
                          ).format(dateOf(widget.day)),
                          1,
                        ),
                      ])
                        Text(
                          line,
                          textAlign: TextAlign.center,
                          maxLines: lines,
                          overflow: TextOverflow.ellipsis,
                          style: style.copyWith(
                            fontSize: wordSize,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 60),
                  child: Center(
                    heightFactor: 1,
                    child: Semantics(
                      identifier: 'habit-entry-notes',
                      child: TextField(
                        controller: _notes,
                        minLines: 1,
                        maxLines: 6,
                        textAlign: TextAlign.center,
                        textCapitalization: TextCapitalization.sentences,
                        keyboardType: TextInputType.text,
                        textInputAction: TextInputAction.done,
                        style: style,
                        decoration: plain.copyWith(hintText: 'Add a Note'),
                        onSubmitted: (_) => _keep(),
                      ),
                    ),
                  ),
                ),
                Container(height: 1, color: c.contrast20),
                SizedBox(
                  height: 48,
                  child: Material(
                    type: MaterialType.transparency,
                    child: habit.isNumerical
                        ? _numberRow(c, style, plain, wordSize)
                        : _yesNoRow(c),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _between(LoopColors c) =>
      Container(width: 1, height: 48, color: c.contrast20);

  Widget _yesNoRow(LoopColors c) {
    final color = habitColor(context, widget.habit.color);
    final choices = [
      (EntryValue.yesManual, HabitGlyph.check, 'Yes', color),
      if (widget.prefs.skipDays)
        (EntryValue.skip, HabitGlyph.skip, 'Skip', color),
      (EntryValue.no, HabitGlyph.times, 'No', c.contrast60),
      if (widget.prefs.questionMarks)
        (EntryValue.unknown, HabitGlyph.question, 'Clear', c.contrast60),
    ];
    return Row(
      children: [
        for (final (i, (value, glyph, label, ink)) in choices.indexed) ...[
          if (i > 0) _between(c),
          Expanded(child: _button(value, glyph, label, ink)),
        ],
      ],
    );
  }

  Widget _button(int value, String glyph, String label, Color ink) => Semantics(
    identifier: 'habit-entry-${label.toLowerCase()}',
    container: true,
    button: true,
    label: label,
    selected: widget.entry.value == value,
    child: InkWell(
      onTap: () => _pop(value),
      child: SizedBox(
        height: 48,
        child: Center(child: GlyphText(glyph, color: ink, size: 12)),
      ),
    ),
  );

  Widget _numberRow(
    LoopColors c,
    TextStyle style,
    InputDecoration plain,
    double wordSize,
  ) {
    Widget word(String id, String text, VoidCallback onTap) => Semantics(
      identifier: id,
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          child: Text(
            text,
            style: style.copyWith(
              fontSize: wordSize,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
    return Row(
      children: [
        Expanded(
          child: Semantics(
            identifier: 'habit-entry-number',
            child: TextField(
              controller: _number,
              autofocus: true,
              textAlign: TextAlign.center,
              style: style,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(
                  RegExp(r'^\d{0,9}([.,]\d{0,3})?'),
                ),
              ],
              decoration: plain,
              onSubmitted: (_) => _saveNumber(),
            ),
          ),
        ),
        _between(c),
        word('habit-entry-save', 'SAVE', _saveNumber),
        if (widget.prefs.skipDays) ...[
          _between(c),
          SizedBox(
            width: 40,
            child: _button(
              EntryValue.skip,
              HabitGlyph.skip,
              'Skip',
              habitColor(context, widget.habit.color),
            ),
          ),
        ],
        if (widget.prefs.questionMarks) ...[
          _between(c),
          SizedBox(
            width: 40,
            child: _button(
              EntryValue.unknown,
              HabitGlyph.question,
              'Clear',
              c.contrast60,
            ),
          ),
        ],
      ],
    );
  }
}

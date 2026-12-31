// The form follows Loop Habit Tracker 2.3.1
// (https://github.com/iSoron/uhabits), GPL-3.0-or-later.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/pick_time.dart';
import 'package:opennutritracker/core/presentation/widgets/page_title.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/features/habits/domain/habit.dart';
import 'package:opennutritracker/features/habits/data/habit_link.dart';
import 'package:opennutritracker/features/habits/domain/habit_list_prefs.dart';
import 'package:opennutritracker/features/habits/presentation/habit_style.dart';
import 'package:opennutritracker/features/habits/presentation/habits_cubit.dart';
import 'package:opennutritracker/features/habits/presentation/loop_theme.dart';

class HabitTypeDialog extends StatelessWidget {
  const HabitTypeDialog({super.key});

  @override
  Widget build(BuildContext context) => LoopTheme(
    builder: (context) {
      final c = LoopColors.of(context);
      final text = Theme.of(context).textTheme;
      Widget choice(HabitType type, String title, String example) => Semantics(
        identifier: 'habit-type-${type.name}',
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Material(
            color: c.card,
            shape: c.cardShape(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => Navigator.of(context).pop(type),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      title,
                      style: text.titleLarge?.copyWith(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      example,
                      style: text.bodyMedium?.copyWith(height: 1.4),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      return Center(
        child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                choice(
                  HabitType.yesNo,
                  'Yes or No',
                  'e.g. Did you wake up early today? Did you exercise? Did you '
                      'play chess?',
                ),
                choice(
                  HabitType.numerical,
                  'Measurable',
                  'e.g. How many km did you run today? How many pages did '
                      'you read?',
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

Future<int?> pickHabitColor(BuildContext context, int current) =>
    showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Change Colour'),
        content: Wrap(
          alignment: WrapAlignment.center,
          spacing: Dimens.spacing8,
          runSpacing: Dimens.spacing8,
          children: [
            for (var i = 0; i < habitColorsLight.length; i++)
              Semantics(
                identifier: 'habit-color-$i',
                button: true,
                selected: i == current,
                label: 'Color ${i + 1}',
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => Navigator.of(context).pop(i),
                  child: CircleAvatar(
                    radius: 22,
                    backgroundColor: habitColor(context, i),
                    child: i == current
                        ? Icon(
                            Icons.check_rounded,
                            color:
                                ThemeData.estimateBrightnessForColor(
                                      habitColor(context, i),
                                    ) ==
                                    Brightness.dark
                                ? Colors.white
                                : Colors.black87,
                          )
                        : null,
                  ),
                ),
              ),
          ],
        ),
      ),
    );

class EditHabitScreen extends StatefulWidget {
  final HabitType type;
  final Habit? existing;

  const EditHabitScreen({super.key, required this.type, this.existing});

  @override
  State<EditHabitScreen> createState() => _EditHabitScreenState();
}

class _EditHabitScreenState extends State<EditHabitScreen> {
  late final Habit? _old = widget.existing;
  late final _name = TextEditingController(text: _old?.name);
  late final _question = TextEditingController(text: _old?.question);
  late final _notes = TextEditingController(text: _old?.description);
  late final _unit = TextEditingController(text: _old?.unit);
  late final _target = TextEditingController(
    text: _old == null ? '' : _plain(_old.targetValue),
  );
  late int _color = _old?.color ?? 11;
  late HabitFrequency _frequency = _old?.frequency ?? HabitFrequency.daily;
  late TargetType _targetType = _old?.targetType ?? TargetType.atLeast;
  late HabitReminder? _reminder = _old?.reminder;
  late List<HabitGoal> _past = _old?.pastGoals ?? const [];
  String? _nameError;
  String? _targetError;
  bool _changed = false;

  static String _plain(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';

  bool get _numerical => widget.type == HabitType.numerical;

  @override
  void dispose() {
    for (final c in [_name, _question, _notes, _unit, _target]) {
      c.dispose();
    }
    super.dispose();
  }

  void _set(VoidCallback change) => setState(() {
    change();
    _changed = true;
  });

  Future<void> _save() async {
    final target = double.tryParse(_target.text.trim().replaceAll(',', '.'));
    setState(() {
      _nameError = _name.text.trim().isEmpty ? "Can't be blank" : null;
      _targetError = _numerical && (target == null || target < 0)
          ? 'Enter a number'
          : null;
    });
    if (_nameError != null || _targetError != null) return;
    final cubit = context.read<HabitsCubit>();
    final base = _old ?? Habit(id: '', name: '', type: widget.type);
    final newTarget = _numerical ? target! : 0.0;
    var habit = base.copyWith(
      name: _name.text.trim(),
      question: _question.text.trim(),
      description: _notes.text.trim(),
      color: _color,
      targetType: _targetType,
      unit: _unit.text.trim(),
      reminder: _reminder,
      clearReminder: _reminder == null,
      pastGoals: _past,
    );
    final old = _old;
    final today = cubit.state.today;
    final goalChanged =
        old != null &&
        (old.frequency != _frequency || old.targetValue != newTarget);
    final logged = (cubit.byId(base.id)?.entries ?? base.entries).keys
        .where((d) => d < today);
    if (goalChanged && logged.isNotEmpty) {
      // A new goal is for the days to come: the days already logged keep
      // the goal they had, unless asked otherwise.
      final first = logged.reduce((a, b) => a < b ? a : b);
      final start = await _askGoalStart(first, today);
      if (start == null || !mounted) return;
      habit = habit.withGoalFrom(
        start.$1,
        frequency: _frequency,
        target: newTarget,
      );
    } else {
      habit = habit.copyWith(frequency: _frequency, targetValue: newTarget);
    }
    if (!mounted) return;
    final navigator = Navigator.of(context);
    if (_reminder != null && _reminder != _old?.reminder) {
      await HabitLink.askToNotify();
    }
    if (_old == null) {
      await cubit.create(habit);
    } else {
      // What was logged meanwhile, from a reminder say, is kept.
      await cubit.update(habit.copyWith(entries: cubit.byId(_old.id)?.entries));
    }
    navigator.pop();
  }

  /// When the new goal starts: a day, or null for every day. Null all
  /// round when the question is dismissed.
  Future<(Day?,)?> _askGoalStart(Day first, Day today) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('When Does the New Goal Start?'),
        children: [
          for (final (id, title, sub) in const [
            ('today', 'Today', 'Days before today keep the goal they had.'),
            ('day', 'Another Day…', 'Pick the day you changed it.'),
            ('all', 'All Days', 'Score every day, past ones too, by the new goal.'),
          ])
            Semantics(
              identifier: 'habit-goal-start-$id',
              child: SimpleDialogOption(
                onPressed: () => Navigator.of(context).pop(id),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.bodyLarge),
                    Text(sub, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    switch (choice) {
      case 'today':
        return (today,);
      case 'all':
        return (null,);
      case 'day':
        if (!mounted) return null;
        final picked = await showDatePicker(
          builder: fitPicker,
          context: context,
          helpText: 'New Goal Starts',
          initialDate: dateOfLocal(today),
          firstDate: dateOfLocal(first),
          lastDate: dateOfLocal(today),
        );
        return picked == null ? null : (dayOf(picked),);
      default:
        return null;
    }
  }

  /// A local midnight for a date picker.
  static DateTime dateOfLocal(Day day) {
    final d = dateOf(day);
    return DateTime(d.year, d.month, d.day);
  }

  String _goalLabel(HabitFrequency f, double target) => _numerical
      ? '${_plain(target)} ${_unit.text.trim()} · ${f.label}'.replaceAll(
          '  ',
          ' ',
        )
      : f.label;

  Widget _earlierGoals(BuildContext context, LoopColors c) {
    final locale = Localizations.localeOf(context).toString();
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            'Earlier Goals',
            style: text.titleSmall?.copyWith(color: c.contrast80),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 2, 4, 4),
          child: Text(
            _past.isEmpty
                ? 'If the goal used to be different, add it so the days '
                      'before keep their score.'
                : 'Each one counts up to its day; after the last, the goal '
                      'above.',
            style: text.bodySmall?.copyWith(color: c.contrast60),
          ),
        ),
        for (final g in _past.reversed)
          Semantics(
            identifier: 'habit-earlier-goal-${g.until}',
            child: ListTile(
              dense: true,
              contentPadding: const EdgeInsets.only(left: 4),
              title: Text(_goalLabel(g.frequency, g.target)),
              subtitle: Text(
                'Until ${DateFormat.yMMMEd(locale).format(dateOf(g.until))}',
              ),
              trailing: IconButton(
                tooltip: 'Remove',
                icon: const Icon(Icons.close_rounded),
                onPressed: () => _set(
                  () => _past = [
                    for (final x in _past)
                      if (x != g) x,
                  ],
                ),
              ),
            ),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Semantics(
            identifier: 'habit-earlier-goal-add',
            child: TextButton.icon(
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Earlier Goal'),
              onPressed: () => _addEarlierGoal(context),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _addEarlierGoal(BuildContext context) async {
    final today = context.read<HabitsCubit>().state.today;
    final entries = _old?.entries.keys ?? const <Day>[];
    final first = entries.isEmpty
        ? today - 365
        : entries.reduce((a, b) => a < b ? a : b);
    final frequency = await _chooseFrequency(context, _frequency);
    if (frequency == null || !context.mounted) return;
    var target = 0.0;
    if (_numerical) {
      final typed = await showDialog<double>(
        context: context,
        builder: (context) => _TargetDialog(initial: _old?.targetValue ?? 0),
      );
      if (typed == null || !context.mounted) return;
      target = typed;
    }
    final until = await showDatePicker(
      builder: fitPicker,
      context: context,
      helpText: 'Last Day of That Goal',
      initialDate: dateOfLocal(today - 1),
      firstDate: dateOfLocal(math.min(first, today - 1)),
      lastDate: dateOfLocal(today - 1),
    );
    if (until == null) return;
    final day = dayOf(until);
    _set(
      () => _past = [
        for (final x in _past)
          if (x.until != day) x,
        HabitGoal(day, frequency, target),
      ]..sort((a, b) => a.until - b.until),
    );
  }

  Future<void> _onBack(BuildContext context) async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard Changes?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep Editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (discard == true && context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => LoopTheme(builder: _form);

  Widget _box(String id, String label, String text, VoidCallback onTap) =>
      Semantics(
        identifier: id,
        child: InkWell(
          borderRadius: Dimens.borderRadiusS,
          onTap: () {
            FocusManager.instance.primaryFocus?.unfocus();
            onTap();
          },
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: label,
              floatingLabelBehavior: FloatingLabelBehavior.always,
              suffixIcon: const Icon(Icons.arrow_drop_down_rounded),
            ),
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
        ),
      );

  Widget _form(BuildContext context) {
    const gap = SizedBox(height: 16);
    final c = LoopColors.of(context);
    return PopScope(
      canPop: !_changed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack(context);
      },
      child: Scaffold(
        backgroundColor: c.window,
        appBar: AppBar(
          title: PageTitle(_old == null ? 'Create Habit' : 'Edit Habit'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Semantics(
                identifier: 'habit-save',
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: c.contrast100,
                    side: BorderSide(color: c.contrast60),
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    shape: const RoundedRectangleBorder(
                      borderRadius: Dimens.borderRadiusS,
                    ),
                  ),
                  onPressed: _save,
                  child: const Text('Save'),
                ),
              ),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(8, 16, 8, 24),
          children: [
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _field(
                      'habit-name',
                      _name,
                      'Name',
                      hint: _numerical ? 'e.g. Run' : 'e.g. Exercise',
                      error: _nameError,
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: MediaQuery.textScalerOf(context).scale(80) + 8,
                    child: Semantics(
                      identifier: 'habit-color',
                      button: true,
                      label: 'Change Colour',
                      child: InkWell(
                        borderRadius: Dimens.borderRadiusS,
                        onTap: () async {
                          final color = await pickHabitColor(context, _color);
                          if (color != null) _set(() => _color = color);
                        },
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Colour',
                            floatingLabelBehavior: FloatingLabelBehavior.always,
                          ),
                          child: Container(
                            height: 24,
                            decoration: BoxDecoration(
                              color: habitColor(context, _color),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            gap,
            _field(
              'habit-question',
              _question,
              'Question',
              hint: _numerical
                  ? 'e.g. How many km did you run today?'
                  : 'e.g. Did you exercise today?',
              lines: 4,
            ),
            gap,
            if (!_numerical)
              _box(
                'habit-frequency',
                'Frequency',
                _frequency.label,
                () => _pickFrequency(context),
              )
            else ...[
              _field('habit-unit', _unit, 'Unit', hint: 'e.g. km'),
              gap,
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _field(
                      'habit-target',
                      _target,
                      'Target',
                      hint: 'e.g. 15',
                      error: _targetError,
                      number: true,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _box(
                      'habit-frequency',
                      'Frequency',
                      _frequency.label,
                      () => _pickFrequency(context),
                    ),
                  ),
                ],
              ),
              gap,
              _box(
                'habit-target-type',
                'Target Type',
                _targetType == TargetType.atLeast ? 'At Least' : 'At Most',
                () => _pickTargetType(context),
              ),
            ],
            if (_old != null) ...[gap, _earlierGoals(context, c)],
            gap,
            _reminderBox(context, c),
            gap,
            _field(
              'habit-notes',
              _notes,
              'Notes',
              hint: '(Optional)',
              lines: 6,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickTargetType(BuildContext context) async {
    final picked = await showDialog<TargetType>(
      context: context,
      builder: (context) => SimpleDialog(
        children: [
          for (final (type, label) in const [
            (TargetType.atLeast, 'At Least'),
            (TargetType.atMost, 'At Most'),
          ])
            SimpleDialogOption(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              onPressed: () => Navigator.of(context).pop(type),
              child: Text(label),
            ),
        ],
      ),
    );
    if (picked != null) _set(() => _targetType = picked);
  }

  Widget _reminderBox(BuildContext context, LoopColors c) {
    final reminder = _reminder;
    final style = Theme.of(context).textTheme.bodyLarge;
    Widget line(String id, String text, VoidCallback onTap, [Widget? end]) =>
        Semantics(
          identifier: id,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 54),
              child: Row(
                children: [
                  Expanded(child: Text(text, style: style)),
                  end ??
                      SizedBox(
                        // In line with the arrow of Frequency above.
                        width: 40,
                        child: Icon(
                          Icons.arrow_drop_down_rounded,
                          color: c.contrast60,
                        ),
                      ),
                ],
              ),
            ),
          ),
        );
    return InputDecorator(
      decoration: const InputDecoration(
        labelText: 'Reminder',
        floatingLabelBehavior: FloatingLabelBehavior.always,
        contentPadding: EdgeInsets.only(left: 16),
        isDense: true,
      ),
      child: Column(
        children: [
          line(
            'habit-reminder',
            reminder == null
                ? 'Off'
                : TimeOfDay(
                    hour: reminder.hour,
                    minute: reminder.minute,
                  ).format(context),
            () => _pickTime(context),
            reminder == null
                ? null
                : Semantics(
                    identifier: 'habit-reminder-off',
                    child: IconButton(
                      tooltip: 'Turn Off',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => _set(() => _reminder = null),
                    ),
                  ),
          ),
          if (reminder != null) ...[
            Container(height: 1, color: c.contrast20),
            line(
              'habit-reminder-days',
              describeWeekdays(reminder.days),
              () => _pickDays(context),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _pickTime(BuildContext context) async {
    // Or the keyboard comes back for the field left behind.
    FocusManager.instance.primaryFocus?.unfocus();
    final old = _reminder;
    final time = await pickTime(
      context,
      initialTime: TimeOfDay(hour: old?.hour ?? 8, minute: old?.minute ?? 0),
    );
    if (time == null) return;
    _set(
      () => _reminder = HabitReminder(time.hour, time.minute, old?.days ?? 127),
    );
  }

  Future<void> _pickDays(BuildContext context) async {
    final old = _reminder;
    if (old == null) return;
    var days = old.days;
    final picked = await showDialog<int>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          scrollable: true,
          title: const Text('Reminder Days'),
          content: Column(
            children: [
              for (final i in const [2, 3, 4, 5, 6, 0, 1])
                Semantics(
                  identifier: 'habit-reminder-day-$i',
                  child: CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      const [
                        'Saturday',
                        'Sunday',
                        'Monday',
                        'Tuesday',
                        'Wednesday',
                        'Thursday',
                        'Friday',
                      ][i],
                    ),
                    value: days & (1 << i) != 0,
                    onChanged: (_) => setDialog(() => days ^= 1 << i),
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: days == 0
                  ? null
                  : () => Navigator.of(context).pop(days),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (picked != null) {
      _set(() => _reminder = HabitReminder(old.hour, old.minute, picked));
    }
  }

  Future<void> _pickFrequency(BuildContext context) async {
    final picked = await _chooseFrequency(context, _frequency);
    if (picked != null) _set(() => _frequency = picked);
  }

  Future<HabitFrequency?> _chooseFrequency(
    BuildContext context,
    HabitFrequency current,
  ) => showDialog<HabitFrequency>(
      context: context,
      builder: (_) => _numerical
          ? SimpleDialog(
              title: const Text('Frequency'),
              children: [
                for (final f in [
                  HabitFrequency.daily,
                  HabitFrequency.weekly,
                  HabitFrequency(1, 30),
                ])
                  Builder(
                    builder: (context) => SimpleDialogOption(
                      onPressed: () => Navigator.of(context).pop(f),
                      child: Text(f.label),
                    ),
                  ),
              ],
            )
          : FrequencyDialog(current: current),
    );

  Widget _field(
    String id,
    TextEditingController controller,
    String label, {
    String? hint,
    String? error,
    bool number = false,
    int lines = 1,
  }) => Semantics(
    identifier: id,
    child: TextField(
      controller: controller,
      minLines: 1,
      maxLines: lines,
      textCapitalization: TextCapitalization.sentences,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : null,
      inputFormatters: number
          ? [
              FilteringTextInputFormatter.allow(
                RegExp(r'^\d{0,9}([.,]\d{0,3})?'),
              ),
            ]
          : null,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        errorText: error,
        floatingLabelBehavior: FloatingLabelBehavior.always,
      ),
      onChanged: (_) {
        if (!_changed) setState(() => _changed = true);
      },
    ),
  );
}

/// The target an earlier goal had.
class _TargetDialog extends StatefulWidget {
  final double initial;

  const _TargetDialog({required this.initial});

  @override
  State<_TargetDialog> createState() => _TargetDialogState();
}

class _TargetDialogState extends State<_TargetDialog> {
  late final _text = TextEditingController(
    text: widget.initial == widget.initial.roundToDouble()
        ? widget.initial.toStringAsFixed(0)
        : '${widget.initial}',
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Target Then'),
    content: TextField(
      controller: _text,
      autofocus: true,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'^\d{0,9}([.,]\d{0,3})?')),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          final v = double.tryParse(_text.text.trim().replaceAll(',', '.'));
          if (v != null && v >= 0) Navigator.of(context).pop(v);
        },
        child: const Text('Next'),
      ),
    ],
  );
}

enum _Every { day, xDays, perWeek, perMonth, inDays }

class FrequencyDialog extends StatefulWidget {
  final HabitFrequency current;

  const FrequencyDialog({super.key, required this.current});

  @override
  State<FrequencyDialog> createState() => _FrequencyDialogState();
}

class _FrequencyDialogState extends State<FrequencyDialog> {
  late _Every _every;
  final _xDays = TextEditingController(text: '3');
  final _perWeek = TextEditingController(text: '3');
  final _perMonth = TextEditingController(text: '10');
  final _times = TextEditingController(text: '3');
  final _inDays = TextEditingController(text: '14');
  String? _error;

  @override
  void initState() {
    super.initState();
    final HabitFrequency(:numerator, :denominator) = widget.current;
    if (denominator == 30 || denominator == 31) {
      _every = _Every.perMonth;
      _perMonth.text = '$numerator';
    } else if (numerator == 1 && denominator == 1) {
      _every = _Every.day;
    } else if (denominator == 7) {
      _every = _Every.perWeek;
      _perWeek.text = '$numerator';
    } else if (numerator == 1) {
      _every = _Every.xDays;
      _xDays.text = '$denominator';
    } else {
      _every = _Every.inDays;
      _times.text = '$numerator';
      _inDays.text = '$denominator';
    }
  }

  @override
  void dispose() {
    for (final c in [_xDays, _perWeek, _perMonth, _times, _inDays]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    int n(TextEditingController c) => int.tryParse(c.text) ?? 0;
    final (num, den) = switch (_every) {
      _Every.day => (1, 1),
      _Every.xDays => (1, n(_xDays)),
      _Every.perWeek => (n(_perWeek), 7),
      _Every.perMonth => (n(_perMonth), 30),
      _Every.inDays => (n(_times), n(_inDays)),
    };
    if (num < 1 || den < 1) {
      setState(() => _error = 'Enter a number above 0.');
      return;
    }
    // More often than daily is daily.
    Navigator.of(
      context,
    ).pop(num >= den ? HabitFrequency.daily : HabitFrequency(num, den));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Frequency'),
    contentPadding: const EdgeInsets.fromLTRB(8, 16, 16, 0),
    content: RadioGroup<_Every>(
      groupValue: _every,
      onChanged: (v) => setState(() => _every = v ?? _every),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _row(_Every.day, ['Every Day']),
          _row(_Every.xDays, ['Every', _xDays, 'Days']),
          _row(_Every.perWeek, [_perWeek, 'Times per Week']),
          _row(_Every.perMonth, [_perMonth, 'Times per Month']),
          _row(_Every.inDays, [_times, 'Times in', _inDays, 'Days']),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(Dimens.spacing8),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      Semantics(
        identifier: 'habit-frequency-save',
        child: FilledButton(onPressed: _save, child: const Text('Save')),
      ),
    ],
  );

  Widget _row(_Every every, List<Object> parts) => Semantics(
    identifier: 'habit-frequency-${every.name}',
    child: InkWell(
      onTap: () => setState(() => _every = every),
      child: Row(
        children: [
          Radio<_Every>(value: every),
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              children: [
                for (final part in parts)
                  if (part is TextEditingController)
                    SizedBox(
                      width: 48,
                      child: TextField(
                        controller: part,
                        textAlign: TextAlign.center,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(3),
                        ],
                        decoration: const InputDecoration(
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(vertical: 8),
                        ),
                        onTap: () => setState(() => _every = every),
                      ),
                    )
                  else
                    Text('$part'),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

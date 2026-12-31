import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/switch_row.dart';
import 'package:opennutritracker/core/presentation/widgets/page_title.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/features/habits/presentation/habit_files.dart';
import 'package:opennutritracker/features/habits/presentation/loop_theme.dart';
import 'package:opennutritracker/features/habits/presentation/habits_cubit.dart';

class HabitSettingsScreen extends StatelessWidget {
  const HabitSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) => LoopTheme(builder: _page);

  Widget _page(BuildContext context) => Scaffold(
    appBar: AppBar(title: const PageTitle('Habit Settings')),
    body: BlocBuilder<HabitsCubit, HabitsState>(
      builder: (context, state) {
        final p = state.prefs;
        final save = context.read<HabitsCubit>().setPrefs;
        return ListView(
          children: [
            _tile(
              'habit-setting-short-toggle',
              'Toggle with Short Press',
              'A single tap puts a check mark, and holding opens the notes. '
                  'Off, it is the other way round.',
              p.shortToggle,
              (v) => save(p.copyWith(shortToggle: v)),
            ),
            _tile(
              'habit-setting-skip',
              'Enable Skip Days',
              'Toggle twice to mark a day as skipped. Skips leave your score '
                  'unchanged and don\'t break your streak.',
              p.skipDays,
              (v) => save(p.copyWith(skipDays: v)),
            ),
            _tile(
              'habit-setting-question',
              'Show Question Marks for Missing Data',
              'Tells days without data from days you said no.',
              p.questionMarks,
              (v) => save(p.copyWith(questionMarks: v)),
            ),
            _tile(
              'habit-setting-reverse',
              'Reverse Order of Days',
              'Shows the newest day on the right.',
              p.reverseDays,
              (v) => save(p.copyWith(reverseDays: v)),
            ),
            _tile(
              'habit-setting-extend-day',
              'Extend Day a Few Hours past Midnight',
              'The new day starts at 3 AM, for those who stay up late.',
              p.extendDay,
              (v) => save(p.copyWith(extendDay: v)),
            ),
            _choice<int>(
              'habit-setting-first-weekday',
              'First Day of the Week',
              p.firstWeekday,
              const {1: 'Monday', 6: 'Saturday', 7: 'Sunday'},
              (v) => save(p.copyWith(firstWeekday: v)),
            ),
            _tile(
              'habit-setting-sticky',
              'Make Reminders Sticky',
              'A reminder stays until you answer it.',
              p.stickyReminders,
              (v) => save(p.copyWith(stickyReminders: v)),
            ),
            _choice<int>(
              'habit-setting-later',
              'Later on a Reminder Means',
              p.laterMinutes,
              const {
                15: '15 Minutes',
                30: '30 Minutes',
                60: '1 Hour',
                120: '2 Hours',
                240: '4 Hours',
              },
              (v) => save(p.copyWith(laterMinutes: v)),
            ),
            const Divider(),
            Semantics(
              identifier: 'habit-import',
              child: ListTile(
                leading: const Icon(Icons.file_open_outlined),
                title: const Text('Import from Loop'),
                subtitle: const Text(
                  'Takes the file that Loop\'s Settings > Export Full Backup '
                  'makes.',
                ),
                onTap: () => importLoopBackup(context),
              ),
            ),
            Semantics(
              identifier: 'habit-export',
              child: ListTile(
                leading: const Icon(Icons.table_chart_outlined),
                title: const Text('Export as CSV'),
                subtitle: const Text(
                  'For a spreadsheet. Your habits are also part of tapIn\'s '
                  'own backup.',
                ),
                onTap: () => exportHabitsCsv(context),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(Dimens.spacing16),
              child: Text(
                'Based on Loop Habit Tracker by Álinson Santos Xavier and '
                'contributors, licensed under the GPL-3.0. '
                'github.com/iSoron/uhabits',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: LoopColors.of(context).contrast60,
                ),
              ),
            ),
          ],
        );
      },
    ),
  );

  Widget _choice<T>(
    String id,
    String title,
    T value,
    Map<T, String> choices,
    ValueChanged<T> onChanged,
  ) => Semantics(
    identifier: id,
    child: ListTile(
      title: Text(title),
      trailing: DropdownButton<T>(
        value: choices.containsKey(value) ? value : choices.keys.first,
        underline: const SizedBox.shrink(),
        alignment: AlignmentDirectional.centerEnd,
        items: [
          for (final e in choices.entries)
            DropdownMenuItem(value: e.key, child: Text(e.value)),
        ],
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      ),
    ),
  );

  Widget _tile(
    String id,
    String title,
    String subtitle,
    bool value,
    ValueChanged<bool> onChanged,
  ) => Semantics(
    identifier: id,
    child: SwitchRow(
      title: title,
      subtitle: subtitle,
      value: value,
      onChanged: onChanged,
    ),
  );
}

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/title_with_reset.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/calendar_day_bloc.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/diary_bloc.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:opennutritracker/features/trends/presentation/bloc/trends_bloc.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// #139: Configurable diary day boundary with minute-level granularity.
///
/// Shift workers, late-eaters, and people whose subjective day spans
/// (say) 04:30 to 04:30 rather than midnight to midnight can shift the
/// rollover so meals and activities logged before their chosen time
/// roll into the previous day. (0, 0) keeps the wall-clock midnight
/// behaviour that everyone else expects.
class DiaryDayBoundaryDialog extends StatefulWidget {
  final SettingsBloc settingsBloc;
  final HomeBloc homeBloc;
  final DiaryBloc diaryBloc;
  final CalendarDayBloc calendarDayBloc;

  const DiaryDayBoundaryDialog({
    super.key,
    required this.settingsBloc,
    required this.homeBloc,
    required this.diaryBloc,
    required this.calendarDayBloc,
  });

  @override
  State<DiaryDayBoundaryDialog> createState() => _DiaryDayBoundaryDialogState();
}

class _DiaryDayBoundaryDialogState extends State<DiaryDayBoundaryDialog> {
  int _hours = 0;
  int _minutes = 0;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final hours = await widget.settingsBloc.getDayStartOffsetHours();
    final minutes = await widget.settingsBloc.getDayStartOffsetMinutes();
    if (!mounted) return;
    setState(() {
      _hours = hours;
      _minutes = minutes;
      _loaded = true;
    });
  }

  Future<void> _save() async {
    await widget.settingsBloc.setDayStartOffset(_hours, _minutes);
    widget.settingsBloc.add(LoadSettingsEvent());
    // Refresh anywhere day rollover affects what's shown: the home
    // dashboard's totals and the calendar day view both partition
    // intake by day boundary, the calendar's markers follow the
    // tracked-day rows that moved with it (#1317), and the Diary's
    // "today" is the logical day, which the boundary just moved (#1360).
    // Trends charts those rows by date, and stays loaded in the main
    // IndexedStack; the refresh keeps the range the user picked.
    widget.homeBloc.add(const LoadItemsEvent());
    widget.diaryBloc.add(const LoadDiaryYearEvent());
    widget.calendarDayBloc.add(RefreshCalendarDayEvent());
    locator<TrendsBloc>().add(const RefreshTrendsEvent());
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      scrollable: true,
      title: TitleWithReset(
        title: s.settingsDayStartLabel,
        action: TextButton(
          onPressed: _loaded
              ? () => setState(() {
                    _hours = 0;
                    _minutes = 0;
                  })
              : null,
          child: Text(s.buttonResetLabel),
        ),
      ),
      content: !_loaded
          ? const SizedBox(
              height: 80,
              child: Center(child: CircularProgressIndicator()),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.settingsDayStartDescription,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                Center(
                  child: Text(
                    s.settingsDayStartTimeLabel(
                      _hours,
                      _minutes.toString().padLeft(2, '0'),
                    ),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                const SizedBox(height: 8),
                Semantics(
                  identifier: 'day-boundary-hours-slider',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.settingsDayStartHoursPickerLabel,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Slider(
                        min: 0,
                        max: 23,
                        divisions: 23,
                        value: _hours.toDouble(),
                        label: '$_hours',
                        onChanged: (v) =>
                            setState(() => _hours = v.round()),
                      ),
                    ],
                  ),
                ),
                Semantics(
                  identifier: 'day-boundary-minutes-slider',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.settingsDayStartMinutesPickerLabel,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Slider(
                        min: 0,
                        max: 59,
                        divisions: 59,
                        value: _minutes.toDouble(),
                        label: _minutes.toString().padLeft(2, '0'),
                        onChanged: (v) =>
                            setState(() => _minutes = v.round()),
                      ),
                    ],
                  ),
                ),
              ],
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.dialogCancelLabel),
        ),
        Semantics(
          identifier: 'day-boundary-save',
          child: FilledButton(
            onPressed: _loaded ? _save : null,
            child: Text(s.dialogOKLabel),
          ),
        ),
      ],
    );
  }
}

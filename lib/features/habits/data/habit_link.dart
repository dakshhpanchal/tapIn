import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/notification_service.dart';
import 'package:opennutritracker/features/habits/domain/habit.dart';
import 'package:opennutritracker/features/habits/presentation/habits_cubit.dart';

/// Ties the habits to Android's reminders and home-screen widgets, which work
/// while the app is closed. They get a copy to draw and remind from, and what
/// is tapped there waits in a queue for the app to take in. The copy is kept
/// encrypted on the native side.
class HabitLink with WidgetsBindingObserver {
  static const channel = MethodChannel('com.tapin.app/habits');
  static final _log = Logger('HabitLink');

  final HabitsCubit _cubit;
  StreamSubscription<HabitsState>? _changes;
  HabitsState? _sent;
  Timer? _soon;
  Future<void> _last = Future.value();

  /// Taps up to this one are saved here and can be dropped there.
  int _ack = 0;

  HabitLink(this._cubit);

  static bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Timer? _midnight;

  /// Moves the habits to the new day when it starts, wherever the app is:
  /// Home shows today's habits too.
  void _scheduleNewDay() {
    _midnight?.cancel();
    final now = DateTime.now();
    final next = _cubit.state.prefs.nextDayAfter(now);
    _midnight = Timer(next.difference(now) + const Duration(seconds: 1), () {
      _cubit.refreshDay();
      _scheduleNewDay();
    });
  }

  Future<void> start() async {
    if (!_supported) return;
    _scheduleNewDay();
    WidgetsBinding.instance.addObserver(this);
    channel.setMethodCallHandler((call) async {
      if (call.method == 'changed') unawaited(takeTaps());
    });
    _changes = _cubit.stream.listen((_) => _pushSoon());
    await takeTaps();
    await push();
  }

  /// A run of ticks goes over once, after the last of them: never in the way
  /// of the tap itself.
  void _pushSoon() {
    _soon?.cancel();
    _soon = Timer(const Duration(milliseconds: 600), () => unawaited(push()));
  }

  void dispose() {
    _midnight?.cancel();
    _soon?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    channel.setMethodCallHandler(null);
    _changes?.cancel();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive && (_soon?.isActive ?? false)) {
      // On its way out: what is waiting goes now.
      _soon?.cancel();
      unawaited(push());
    }
    if (state != AppLifecycleState.resumed) return;
    _cubit.refreshDay();
    // Timers do not run while the phone sleeps.
    _scheduleNewDay();
    unawaited(takeTaps());
  }

  /// One at a time, in order.
  Future<void> _run(Future<void> Function() work) =>
      _last = _last.then((_) async {
        try {
          await work();
        } on MissingPluginException {
          // Nothing on the other side: tests, other platforms.
        } on PlatformException catch (e) {
          _log.warning('Habit widgets and reminders: ${e.message}');
        }
      });

  /// Takes in what was tapped on a widget or a reminder.
  Future<void> takeTaps() => _run(() async {
    final profile = _cubit.state.profileId;
    final raw = await channel.invokeMethod<String>('take', profile);
    final taps = jsonDecode(raw ?? '[]') as List;
    if (taps.isEmpty) return;
    for (final tap in taps.cast<Map<String, dynamic>>()) {
      // Switched meanwhile: they wait for their own profile.
      if (_cubit.state.profileId != profile) return;
      final id = tap['habit'] as String;
      final day = tap['day'] as int;
      final seq = tap['seq'] as int;
      if (seq > _ack) {
        final notes = _cubit.byId(id)?.entries[day]?.notes ?? '';
        await _cubit.setEntry(id, day, HabitEntry(tap['value'] as int, notes));
        _ack = seq;
      }
    }
    _sent = null;
    await _push();
  });

  Future<void> push() => _run(_push);

  Future<void> _push() async {
    final state = _cubit.state;
    final sent = _sent;
    if (sent != null &&
        identical(sent.habits, state.habits) &&
        identical(sent.prefs, state.prefs) &&
        sent.profileId == state.profileId) {
      return;
    }
    await channel.invokeMethod<void>('push', {
      'snapshot': snapshotOf(state),
      'ack': _ack,
    });
    _sent = state;
  }

  /// Each habit as it was last written out, so a tick writes out one.
  static final _written = Expando<String>();

  @visibleForTesting
  static String snapshotOf(HabitsState state) {
    final head = jsonEncode({
      'profile': state.profileId,
      'skip': state.prefs.skipDays,
      'question': state.prefs.questionMarks,
      'extend': state.prefs.extendDay,
      'sticky': state.prefs.stickyReminders,
      'later': state.prefs.laterMinutes,
      'firstWeekday': state.prefs.firstWeekday,
      'scoreBucket': state.prefs.scoreBucket,
    });
    final habits = [
      for (final h in state.habits)
        if (!h.archived) _written[h] ??= _write(h),
    ];
    return '${head.substring(0, head.length - 1)},'
        '"habits":[${habits.join(',')}]}';
  }

  static String _write(Habit h) => jsonEncode({
    'id': h.id,
    'name': h.name,
    'question': h.question,
    'color': h.color,
    'numerical': h.isNumerical,
    'num': h.frequency.numerator,
    'den': h.frequency.denominator,
    'atMost': h.targetType == TargetType.atMost,
    'target': h.targetValue,
    'unit': h.unit,
    'reminder': ?h.reminder?.toJson(),
    if (h.pastGoals.isNotEmpty)
      'past': [for (final g in h.pastGoals) g.toJson()],
    // The notes stay here: nothing out there shows them.
    'entries': {
      for (final e in h.entries.entries)
        if (e.value.value != EntryValue.unknown) '${e.key}': e.value.value,
    },
  });

  /// What a tap on a reminder or widget asked to see, once.
  static Future<({String habit, bool enter})?> consumeOpen() async {
    if (!_supported) return null;
    try {
      final raw = await channel.invokeMapMethod<String, Object?>('consumeOpen');
      final habit = raw?['habit'];
      if (habit is! String) return null;
      return (habit: habit, enter: raw?['enter'] == true);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static String? _launch;

  /// Makes the launch screen match the app: "light", "dark" or "system".
  static void setLaunchScreen(String mode) {
    if (!_supported || _launch == mode) return;
    _launch = mode;
    channel.invokeMethod<void>('splash', mode).ignore();
  }

  /// Tells Android the app is up, which it notes in its log: how long opening
  /// took, from the tap.
  static void reportDrawn() {
    if (!_supported) return;
    channel.invokeMethod<void>('drawn').ignore();
  }

  /// A reminder needs the permission to notify.
  static Future<void> askToNotify() async {
    if (!_supported || !locator.isRegistered<NotificationService>()) return;
    try {
      await locator<NotificationService>().requestPermission();
    } catch (e) {
      _log.fine('Could not ask for notifications: $e');
    }
  }
}

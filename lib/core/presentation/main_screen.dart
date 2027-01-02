import 'dart:async';

import 'package:opennutritracker/features/habits/presentation/habits_page.dart';
import 'package:opennutritracker/core/presentation/widgets/app_sheet.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/scheduler.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/features/habits/data/habit_link.dart';
import 'package:opennutritracker/features/habits/presentation/habit_screen.dart';
import 'package:opennutritracker/features/habits/presentation/habits_cubit.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/presentation/widgets/add_item_bottom_sheet.dart';
import 'package:opennutritracker/core/presentation/widgets/demo_mode_banner.dart';
import 'package:opennutritracker/features/gym/presentation/active_workout_screen.dart';
import 'package:opennutritracker/features/gym/presentation/gym_cubit.dart';
import 'package:opennutritracker/features/gym/presentation/gym_page.dart';
import 'package:opennutritracker/features/gym/presentation/workout_live_update.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/meal_type_suggester.dart';
import 'package:opennutritracker/features/diary/diary_page.dart';
import 'package:opennutritracker/core/presentation/widgets/home_appbar.dart';
import 'package:opennutritracker/features/home/home_page.dart';
import 'package:opennutritracker/core/presentation/widgets/main_appbar.dart';
import 'package:opennutritracker/core/presentation/widgets/tab_shown.dart';
import 'package:opennutritracker/features/trends/presentation/trends_page.dart';
import 'package:opennutritracker/generated/l10n.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> with WidgetsBindingObserver {
  int _selectedPageIndex = 0;
  bool _isDemoData = false;

  /// The Add button is out of the way while the page is scrolled down, so it
  /// never covers what is being read.
  bool _addHidden = false;

  late List<Widget> _bodyPages;
  late List<PreferredSizeWidget> _appbarPages;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadConfigDrivenUi();
    _maybeOpenHabit();
    _maybeOpenWorkout();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => HabitLink.reportDrawn(),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    // The activity is singleTop, so a tap on a habit's reminder or widget, or
    // on the workout's notification, never rebuilds this screen: a resume is the only signal.
    if (state == AppLifecycleState.resumed) {
      _maybeOpenHabit();
      _maybeOpenWorkout();
    }
  }

  /// A habit's reminder or widget was tapped.
  Future<void> _maybeOpenHabit() async {
    final open = await HabitLink.consumeOpen();
    if (open == null || !mounted) return;
    final cubit = context.read<HabitsCubit>();
    final habit = cubit.byId(open.habit);
    if (habit == null) return;
    if (!open.enter) return openHabit(context, habit.id);
    cubit.refreshDay();
    await tapHabitDay(context, habit, cubit.state.today, long: true);
  }

  /// The running workout's notification was tapped.
  Future<void> _maybeOpenWorkout() async {
    if (!await WorkoutLiveUpdate.consumeOpen() || !mounted) return;
    final gym = context.read<GymCubit>();
    if (!gym.state.loaded) await gym.load();
    if (!mounted || gym.state.active == null) return;
    // Going back from the workout leads to the Gym tab.
    _setPage(2);
    ActiveWorkoutScreen.open(context);
  }

  // Checked once per screen instance rather than kept live — leaving demo mode
  // always replaces this whole screen with the onboarding route (see
  // DemoModeBanner), so there is no in-place transition to react to.
  Future<void> _loadConfigDrivenUi() async {
    final config = await locator<GetConfigUsecase>().getConfig();
    if (!mounted) return;
    setState(() => _isDemoData = config.isDemoData);
  }

  @override
  void didChangeDependencies() {
    _bodyPages = [
      const HomePage(),
      const DiaryPage(),
      const GymPage(),
      const TrendsPage(),
      const HabitsPage(),
    ];
    _appbarPages = [
      const HomeAppbar(),
      MainAppbar(title: S.of(context).diaryLabel, icon: const Icon(Icons.book_rounded)),
      MainAppbar(title: 'Gym', icon: const Icon(Icons.fitness_center_rounded)),
      MainAppbar(title: S.of(context).trendsLabel, icon: const Icon(Icons.insights_rounded)),
      const HabitsAppbar(),
    ];
    super.didChangeDependencies();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    return Scaffold(
      appBar: _appbarPages[_selectedPageIndex],
      body: Column(
        children: [
          if (_isDemoData) const DemoModeBanner(),
          Expanded(
            child: NotificationListener<UserScrollNotification>(
              onNotification: _onScroll,
              child: Stack(
                children: [
                  _LazyIndexedStack(
                    index: _selectedPageIndex,
                    children: _bodyPages,
                  ),
                  if (_selectedPageIndex <= 1) _AddFade(shown: !_addHidden),
                ],
              ),
            ),
          ),
        ],
      ),
      // Adding food only makes sense from Home and the Diary.
      floatingActionButton: _selectedPageIndex > 1 || _addHidden
          ? null
          : Semantics(
              identifier: 'fab-add-item',
              child: FloatingActionButton(
                onPressed: () => _onFabPressed(context),
                tooltip: S.of(context).addLabel,
                child: const Icon(Icons.add, size: 30),
              ),
            ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      bottomNavigationBar: BottomAppBar(
        color: palette.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 78,
        padding: EdgeInsets.zero,
        // Equal items; You is in the bar at the top. The Add button floats
        // above the bar rather than sitting in a notch.
        child: Row(
          children: [
            _NavItem(
              id: 'nav-home',
              icon: Icons.home_outlined,
              selectedIcon: Icons.home_rounded,
              label: S.of(context).homeLabel,
              index: 0,
              selectedIndex: _selectedPageIndex,
              palette: palette,
              onTap: _setPage,
            ),
            _NavItem(
              id: 'nav-diary',
              icon: Icons.book_outlined,
              selectedIcon: Icons.book_rounded,
              label: S.of(context).diaryLabel,
              index: 1,
              selectedIndex: _selectedPageIndex,
              palette: palette,
              onTap: _setPage,
            ),
            _NavItem(
              id: 'nav-gym',
              icon: Icons.fitness_center_outlined,
              selectedIcon: Icons.fitness_center_rounded,
              label: 'Gym',
              index: 2,
              selectedIndex: _selectedPageIndex,
              palette: palette,
              onTap: _setPage,
            ),
            _NavItem(
              id: 'nav-trends',
              icon: Icons.insights_outlined,
              selectedIcon: Icons.insights_rounded,
              label: S.of(context).trendsLabel,
              index: 3,
              selectedIndex: _selectedPageIndex,
              palette: palette,
              onTap: _setPage,
            ),
            _NavItem(
              id: 'nav-habits',
              icon: Icons.task_alt_outlined,
              selectedIcon: Icons.task_alt_rounded,
              label: 'Habits',
              index: 4,
              selectedIndex: _selectedPageIndex,
              palette: palette,
              onTap: _setPage,
            ),
          ],
        ),
      ),
    );
  }

  void _setPage(int selectedIndex) {
    setState(() {
      _selectedPageIndex = selectedIndex;
      _addHidden = false;
    });
  }

  /// Hides the Add button on the way down; back on the way up, and at the end
  /// of the page, which leaves room for it.
  bool _onScroll(UserScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    final hidden = switch (n.direction) {
      ScrollDirection.reverse => true,
      ScrollDirection.forward => false,
      ScrollDirection.idle => _addHidden && n.metrics.extentAfter > 0,
    };
    if (hidden != _addHidden) setState(() => _addHidden = hidden);
    return false;
  }

  Future<void> _onFabPressed(BuildContext context) async {
    final config = await locator<GetConfigUsecase>().getConfig();
    if (!context.mounted) return;
    // On the Diary the sheet logs to the day being viewed, not always today.
    final day = _selectedPageIndex == 1
        ? (diaryViewedDay ?? DateTime.now())
        : DateTime.now();
    showAppSheet(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext context) {
        return AddItemBottomSheet(
          day: day,
          showActivityTracking: config.showActivityTracking,
          usesImperialUnits: config.usesImperialFoodUnits,
          suggestedType: MealTypeSuggester.suggestFromTime(
            DateTime.now(),
            mealSharesPct: config.mealKcalSharesPct,
          ),
        );
      },
    );
  }
}

/// Fades the page out behind the Add button, so that a row at rest under it
/// ends softly instead of running into the button.
class _AddFade extends StatelessWidget {
  final bool shown;
  const _AddFade({required this.shown});

  @override
  Widget build(BuildContext context) {
    final canvas = Theme.of(context).scaffoldBackgroundColor;
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      height: 104,
      child: IgnorePointer(
        child: AnimatedOpacity(
          opacity: shown ? 1 : 0,
          duration: const Duration(milliseconds: 150),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [canvas.withValues(alpha: 0), canvas, canvas],
                stops: const [0, 0.45, 1],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final String id;
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final int index;
  final int selectedIndex;
  final AppPalette palette;
  final void Function(int) onTap;

  const _NavItem({
    required this.id,
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.index,
    required this.selectedIndex,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final selected = index == selectedIndex;
    final color = selected
        ? Theme.of(context).colorScheme.primaryText
        : palette.textMuted;
    return Expanded(
      child: Semantics(
        identifier: id,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => onTap(index),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(selected ? selectedIcon : icon, color: color, size: 26),
                const SizedBox(height: 3),
                // On one line and inside the bar at any text size.
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: Theme.of(
                        context,
                      ).textTheme.labelSmall?.copyWith(color: color),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// An [IndexedStack] that builds a tab the first time it is shown and keeps it
/// (and its scroll position) afterwards. Opening the app no longer pays for
/// every tab, such as the charts on Trends, up front.
class _LazyIndexedStack extends StatefulWidget {
  final int index;
  final List<Widget> children;

  const _LazyIndexedStack({required this.index, required this.children});

  @override
  State<_LazyIndexedStack> createState() => _LazyIndexedStackState();
}

class _LazyIndexedStackState extends State<_LazyIndexedStack> {
  late final Set<int> _built = {widget.index};

  /// Builds the tabs not opened yet, one at a time while nothing is going on,
  /// so that the first visit to one does not stop for it.
  Timer? _ahead;
  DateTime _touched = DateTime.now();

  @override
  void initState() {
    super.initState();
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    // Not where widgets are tested: a timer of ours would outlive the test.
    if (kReleaseMode) {
      _ahead = Timer.periodic(const Duration(milliseconds: 700), _buildAhead);
    }
  }

  @override
  void dispose() {
    _ahead?.cancel();
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    super.dispose();
  }

  void _onPointer(PointerEvent event) => _touched = DateTime.now();

  void _buildAhead(Timer timer) {
    final next = [
      for (var i = 0; i < widget.children.length; i++)
        if (!_built.contains(i)) i,
    ].firstOrNull;
    if (next == null) return timer.cancel();
    // A fling goes on after the finger is gone.
    final quiet =
        DateTime.now().difference(_touched) > const Duration(seconds: 2) &&
        !SchedulerBinding.instance.hasScheduledFrame;
    if (quiet) setState(() => _built.add(next));
  }

  @override
  void didUpdateWidget(_LazyIndexedStack old) {
    super.didUpdateWidget(old);
    _built.add(widget.index);
  }

  @override
  Widget build(BuildContext context) {
    return IndexedStack(
      index: widget.index,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          TabShown(
            shown: i == widget.index,
            child: _built.contains(i)
                ? widget.children[i]
                : const SizedBox.shrink(),
          ),
      ],
    );
  }
}

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/app_theme.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/features/habits/data/habit_repository.dart';
import 'package:opennutritracker/features/habits/domain/habit.dart';
import 'package:opennutritracker/features/habits/presentation/habit_screen.dart';
import 'package:opennutritracker/features/habits/presentation/habit_settings_screen.dart';
import 'package:opennutritracker/features/habits/presentation/habits_cubit.dart';
import 'package:opennutritracker/features/habits/presentation/habits_page.dart';
import 'package:opennutritracker/features/habits/presentation/loop_theme.dart';
import 'package:opennutritracker/generated/l10n.dart';

class _Db extends Fake implements HiveDBProvider {
  _Db(this.box);
  final Box<String> box;
  @override
  Box<String>? get habitBox => box;
  @override
  String get activeProfileId => 'p1';
  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}
}

void main() {
  tearDown(() {
    AppPalette.light = AppPalette.baseLight;
    AppPalette.dark = AppPalette.baseDark;
  });

  // Surfaces from a wallpaper, as Material You gives them.
  final wallpaper = AppPalette.baseDark.withSurfaces(
    canvas: const Color(0xFF10140F),
    surface: const Color(0xFF1C211A),
    surfaceMuted: const Color(0xFF272B25),
    border: const Color(0xFF42493F),
    textStrong: const Color(0xFFE0E4DA),
    textMuted: const Color(0xFFC2C9BC),
  );

  for (final (name, palette) in [
    ('light', AppPalette.baseLight),
    ('dark', AppPalette.baseDark),
    ('Material You', wallpaper),
  ]) {
    testWidgets('habits stand on the app surfaces, $name', (tester) async {
      palette.brightness == Brightness.dark
          ? AppPalette.dark = palette
          : AppPalette.light = palette;
      late HabitsCubit cubit;
      await tester.runAsync(() async {
        final box = await Hive.openBox<String>(
          'surfaces_$name',
          bytes: Uint8List(0),
        );
        final db = _Db(box);
        final repo = HabitRepository(db);
        await repo.save(Habit(id: 'h', name: 'Read'));
        cubit = HabitsCubit(repo, db)..load();
      });
      addTearDown(cubit.close);

      Future<void> show(Widget home) async {
        await tester.pumpWidget(
          BlocProvider<HabitsCubit>.value(
            value: cubit,
            child: MaterialApp(
              theme: buildAppTheme(palette),
              localizationsDelegates: S.localizationsDelegates,
              home: home,
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      ShapeBorder? cardAround(Finder what) => tester
          .widgetList<Material>(
            find.ancestor(of: what, matching: find.byType(Material)),
          )
          .firstWhere((m) => m.color == palette.surface)
          .shape;

      await show(const Scaffold(body: HabitsPage()));
      final behind = tester
          .widgetList<ColoredBox>(
            find.ancestor(
              of: find.text('Read'),
              matching: find.byType(ColoredBox),
            ),
          )
          .map((b) => b.color);
      expect(behind, contains(palette.canvas));
      expect(
        (cardAround(find.text('Read'))! as RoundedRectangleBorder).side.color,
        palette.border,
      );

      await show(const HabitScreen(habitId: 'h'));
      expect(
        Theme.of(tester.element(find.text('Overview'))).scaffoldBackgroundColor,
        palette.canvas,
      );
      expect(cardAround(find.text('Overview')), isNotNull);

      await show(const HabitSettingsScreen());
      final context = tester.element(find.text('Enable Skip Days'));
      expect(Theme.of(context).scaffoldBackgroundColor, palette.canvas);
      expect(Theme.of(context).dialogTheme.backgroundColor, palette.surface);

      final c = LoopColors.of(context);
      for (final (ink, on) in [
        (c.contrast60, c.window),
        (c.contrast60, c.card),
        (c.contrast100, c.card),
        (c.inkOn(c.contrast20), c.contrast20),
      ]) {
        expect(contrastRatio(ink, on), greaterThanOrEqualTo(4.5));
      }
      expect(contrastRatio(c.contrast40, c.card), greaterThanOrEqualTo(3));
      await tester.pumpWidget(const SizedBox());
    });
  }
}

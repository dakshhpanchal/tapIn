import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/data/repository/config_repository.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/body_weight_unit_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/theme_mode_provider.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/calendar_day_bloc.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/diary_bloc.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/profile/presentation/bloc/profile_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/export_import_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/widgets/export_import_dialog.dart';
import 'package:opennutritracker/features/trends/presentation/bloc/trends_bloc.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

/// Sits in the state an import ends in, so the dialog runs its reload.
class _SucceededExportImportBloc extends Fake implements ExportImportBloc {
  _SucceededExportImportBloc(this.done);

  final ExportImportDone done;

  @override
  ExportImportState get state => ExportImportSuccess(done);

  @override
  Stream<ExportImportState> get stream =>
      const Stream<ExportImportState>.empty();
}

final _events = <Object>[];

class _HomeBloc extends Fake implements HomeBloc {
  @override
  void add(HomeEvent event) => _events.add(event);
}

class _DiaryBloc extends Fake implements DiaryBloc {
  @override
  void add(DiaryEvent event) => _events.add(event);
}

class _CalendarDayBloc extends Fake implements CalendarDayBloc {
  @override
  void add(CalendarDayEvent event) => _events.add(event);
}

class _SettingsBloc extends Fake implements SettingsBloc {
  @override
  void add(SettingsEvent event) => _events.add(event);
}

class _ProfileBloc extends Fake implements ProfileBloc {
  @override
  void add(ProfileEvent event) => _events.add(event);
}

class _TrendsBloc extends Fake implements TrendsBloc {
  _TrendsBloc(this.state);

  @override
  final TrendsState state;

  @override
  void add(TrendsEvent event) => _events.add(event);
}

/// The settings a restore brought back.
class _Configs extends Fake implements ConfigRepository {
  @override
  Future<ConfigEntity> getConfig() async =>
      ConfigEntity(true, true, true, AppThemeEntity.dark, accentColor: 7);
}

void main() {
  late ThemeModeProvider look;

  void register(
    TrendsState trendsState, {
    ExportImportDone done = ExportImportDone.imported,
  }) {
    look = ThemeModeProvider(
      appTheme: AppThemeEntity.system,
      useMaterialYou: true,
    );
    _events.clear();
    locator
      ..registerSingleton<ExportImportBloc>(_SucceededExportImportBloc(done))
      ..registerSingleton<ConfigRepository>(_Configs())
      ..registerSingleton<HomeBloc>(_HomeBloc())
      ..registerSingleton<DiaryBloc>(_DiaryBloc())
      ..registerSingleton<CalendarDayBloc>(_CalendarDayBloc())
      ..registerSingleton<SettingsBloc>(_SettingsBloc())
      ..registerSingleton<ProfileBloc>(_ProfileBloc())
      ..registerSingleton<TrendsBloc>(_TrendsBloc(trendsState));
  }

  Future<void> pumpDialog(WidgetTester tester) => tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: look,
      child: const MaterialApp(
        localizationsDelegates: [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: [Locale('en')],
        home: Scaffold(body: ExportImportDialog()),
      ),
    ),
  );

  tearDown(locator.reset);

  testWidgets('a finished import reloads the blocs that show goal settings, '
      'keeping the Trends range (#1363)', (tester) async {
    register(
      const TrendsLoaded(
        rangeDays: 30,
        windowDays: 30,
        days: [],
        priorWeek: [],
        weight: [],
        bodyWeightUnit: BodyWeightUnit.kg,
        targetWeightKg: null,
        waterByDay: {},
        waterGoalMl: 2000,
      ),
    );

    await pumpDialog(tester);

    expect(_events, contains(isA<LoadSettingsEvent>()));
    expect(_events, contains(isA<LoadProfileEvent>()));
    expect(_events, contains(isA<LoadItemsEvent>()));
    expect(_events, contains(isA<LoadDiaryYearEvent>()));
    expect(_events, contains(const LoadTrendsEvent(rangeDays: 30)));
  });

  testWidgets('Trends is left to load itself when it never has', (
    tester,
  ) async {
    register(const TrendsInitial());

    await pumpDialog(tester);

    expect(_events.whereType<LoadTrendsEvent>(), isEmpty);
  });

  testWidgets('a restore applies its theme and colours at once', (
    tester,
  ) async {
    register(const TrendsInitial());
    await pumpDialog(tester);
    await tester.pumpAndSettle();
    expect(look.appTheme, AppThemeEntity.dark);
    expect(look.useMaterialYou, isFalse);
    expect(look.accentColor, 7);
    expect(find.text('Import Successful'), findsOneWidget);
  });

  testWidgets('an export says so and reloads nothing', (tester) async {
    register(const TrendsInitial(), done: ExportImportDone.exported);
    await pumpDialog(tester);
    expect(find.text('Export Successful'), findsOneWidget);
    expect(_events, isEmpty);
  });
}

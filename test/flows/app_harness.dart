import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_gender_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_pal_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_weight_goal_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/add_user_usecase.dart';
import 'package:opennutritracker/core/data/repository/intake_repository.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/core/utils/locale_provider.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/theme_mode_provider.dart';
import 'package:opennutritracker/core/utils/url_const.dart';
import 'package:opennutritracker/main.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:provider/provider.dart';

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.root);
  final String root;
  @override
  Future<String?> getApplicationDocumentsPath() async => root;
  @override
  Future<String?> getApplicationSupportPath() async => root;
  @override
  Future<String?> getApplicationCachePath() async => root;
  @override
  Future<String?> getTemporaryPath() async => root;
}

/// The whole app as it ships, with its real storage in a temporary folder and
/// without a network, driven the way a user does.
class AppHarness {
  AppHarness(this.tester);

  final WidgetTester tester;

  static Future<AppHarness> start(
    WidgetTester tester, {
    Size size = const Size(360, 800),
    double textScale = 1,
    bool dark = false,
  }) async {
    final app = AppHarness(tester);
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    FlutterSecureStorage.setMockInitialValues({});
    // A camera the user has not allowed.
    const scanner = 'dev.steenbakker.mobile_scanner/scanner';
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('$scanner/method'),
      (call) async => switch (call.method) {
        'state' => 2,
        'request' => false,
        _ => null,
      },
    );
    for (final name in ['event', 'deviceOrientation']) {
      messenger.setMockStreamHandler(
        EventChannel('$scanner/$name'),
        MockStreamHandler.inline(onListen: (_, _) {}),
      );
    }
    final dir = Directory.systemTemp.createTempSync('tapin_flow');
    await tester.runAsync(() async {
      final font = File('fonts/Nunito.ttf').readAsBytesSync();
      await (FontLoader(
        'Nunito',
      )..addFont(Future.value(ByteData.sublistView(font)))).load();
      PathProviderPlatform.instance = _Paths(dir.path);
      await initLocator();
      await locator<AddUserUsecase>().addUser(
        UserEntity(
          birthday: DateTime(1995, 5, 5),
          heightCM: 178,
          weightKG: 80,
          gender: UserGenderEntity.male,
          goal: UserWeightGoalEntity.maintainWeight,
          pal: UserPALEntity.active,
        ),
      );
      final config = locator<AddConfigUsecase>();
      await config.setConfigHasAcceptedPolicy(true);
      await config.setConfigPolicyNoticeRevisionSeen(URLConst.policyRevision);
    });
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        // Limited: after a failed step a write can be left that never ends.
        const limit = Duration(seconds: 3);
        await locator.reset().timeout(limit, onTimeout: () {});
        await Hive.close().timeout(limit, onTimeout: () {});
        dir.deleteSync(recursive: true);
      });
    });
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(
            create: (_) => ThemeModeProvider(
              appTheme: dark ? AppThemeEntity.dark : AppThemeEntity.light,
            ),
          ),
          ChangeNotifierProvider(create: (_) => LocaleProvider()),
          ChangeNotifierProvider(
            create: (_) => EnergyUnitProvider(usesKilojoules: false),
          ),
        ],
        child: const OpenNutriTrackerApp(userInitialized: true),
      ),
    );
    await app.settle();
    if (find.byType(AlertDialog).evaluate().isNotEmpty) {
      await app.tapText('I Understand');
    }
    expect(find.byType(AlertDialog), findsNothing, reason: 'the disclaimer');
    return app;
  }

  /// Lets storage finish and the screen catch up with it. Not pumpAndSettle:
  /// Home has animations that go on.
  Future<void> settle([int rounds = 8]) async {
    for (var i = 0; i < rounds; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  Future<void> tap(Finder finder) async {
    expect(finder, findsWidgets, reason: 'on screen: ${texts()}');
    await tester.ensureVisible(finder.first);
    await tester.pump();
    final free = finder.hitTestable();
    expect(free, findsWidgets, reason: '$finder is covered: ${texts()}');
    await tester.tap(free.first);
    await settle();
  }

  Future<void> tapText(String text) => tap(find.text(text));

  /// Taps the middle of the widget with [id], as a finger would: that can be
  /// the space between an icon and its label.
  Future<void> tapId(String id) async {
    expect(byId(id), findsWidgets, reason: '$id, on screen: ${texts()}');
    await tester.ensureVisible(byId(id).first);
    await tester.pump();
    await tester.tapAt(tester.getCenter(byId(id).first));
    await settle();
  }

  /// Scrolls the page in front down until [finder] is on it.
  Future<void> reach(Finder finder) async {
    for (var i = 0; i < 20 && finder.hitTestable().evaluate().isEmpty; i++) {
      await tester.dragFrom(
        tester.getCenter(find.byType(Navigator).first),
        const Offset(0, -200),
      );
      await settle(2);
    }
  }

  Finder byId(String id) => find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.identifier == id,
  );

  Future<void> type(Finder field, String text) async {
    await tester.enterText(field, text);
    await settle();
  }

  Future<void> back() async {
    await tester.binding.handlePopRoute();
    await settle();
  }

  Future<void> open(String route, {Object? arguments}) async {
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .pushNamed(route, arguments: arguments);
    await settle();
  }

  /// The text of everything on the screen in front, for a failing test.
  List<String> texts() => [
    for (final e in find.byType(Text).hitTestable().evaluate())
      if (e.widget case final Text t) t.data ?? t.textSpan!.toPlainText(),
  ];

  /// A text field by its label.
  Finder field(String label) => find.byWidgetPredicate(
    (w) => w is TextField && w.decoration?.labelText == label,
  );

  Future<List<IntakeEntity>> diary() async => (await tester.runAsync(
    () async => [
      for (final dbo in await locator<IntakeRepository>().getAllIntakesDBO())
        IntakeEntity.fromIntakeDBO(dbo),
    ],
  ))!;
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/data/data_source/health/health_service.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:opennutritracker/features/steps/presentation/steps_settings_actions.dart';
import 'package:opennutritracker/generated/l10n.dart';

class _Refused extends Fake implements HealthService {
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<bool> requestStepsPermission() async => false;
}

class _Settings extends Fake implements SettingsBloc {}

void main() {
  tearDown(() => locator.reset());

  testWidgets('a refusal leads to the setting in Health Connect', (
    tester,
  ) async {
    locator.registerSingleton<HealthService>(_Refused());
    final calls = <String>[];
    const channel = MethodChannel('com.opennutritracker/health_connect');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call.method);
      return true;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  StepsSettingsActions(_Settings()).setHealthSync(context, true),
              child: const Text('sync'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('sync'));
    await tester.pumpAndSettle();
    final s = S.of(tester.element(find.text('sync')));
    await tester.tap(find.text(s.healthSyncDisclosureContinueAction));
    await tester.pumpAndSettle();
    expect(find.text(s.stepsHealthDenied), findsOneWidget);
    await tester.tap(find.text(s.stepsHealthOpen));
    await tester.pump();
    expect(calls, ['openPermissions']);
  });
}

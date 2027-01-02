import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/gym/presentation/active_workout_screen.dart';
import 'package:opennutritracker/features/gym/presentation/gym_cubit.dart';

import 'app_harness.dart';

void main() {
  var tapped = false;

  setUp(() {
    tapped = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('com.tapin.app/workout_live'),
          (call) async {
            if (call.method == 'areNotificationsEnabled') return true;
            if (call.method != 'consumeOpen') return null;
            final was = tapped;
            tapped = false;
            return was;
          },
        );
  });

  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('com.tapin.app/workout_live'),
          null,
        ),
  );

  Future<void> comeBack(AppHarness app, {required bool byNotification}) async {
    final binding = app.tester.binding;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tapped = byNotification;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await app.settle();
  }

  final workout = find.byType(ActiveWorkoutScreen, skipOffstage: false);

  Future<AppHarness> withWorkout(WidgetTester tester) async {
    final app = await AppHarness.start(tester);
    await tester.runAsync(() async {
      await locator<GymCubit>().load();
      await locator<GymCubit>().startEmptyWorkout();
    });
    await app.settle();
    return app;
  }

  testWidgets('a tap on the notification opens the workout, once', (
    tester,
  ) async {
    final app = await withWorkout(tester);
    await comeBack(app, byNotification: false);
    expect(workout, findsNothing);

    await comeBack(app, byNotification: true);
    expect(workout.hitTestable(), findsOneWidget);
    await comeBack(app, byNotification: true);
    expect(workout, findsOneWidget);

    await app.back();
    expect(workout, findsNothing);
    expect(find.text('Resume').hitTestable(), findsOneWidget);
  });

  testWidgets('it goes back to a workout left open under another screen', (
    tester,
  ) async {
    final app = await withWorkout(tester);
    await comeBack(app, byNotification: true);
    await app.tapText('Add Exercise');
    expect(workout.hitTestable(), findsNothing);
    await comeBack(app, byNotification: true);
    expect(workout, findsOneWidget);
    expect(workout.hitTestable(), findsOneWidget);
  });

  testWidgets('a tap after the workout has ended opens nothing', (
    tester,
  ) async {
    final app = await withWorkout(tester);
    await tester.runAsync(() => locator<GymCubit>().discardWorkout());
    await comeBack(app, byNotification: true);
    expect(workout, findsNothing);
  });
}

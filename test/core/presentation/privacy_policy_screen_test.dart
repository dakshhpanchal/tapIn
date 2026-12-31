import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/presentation/privacy_policy_screen.dart';
import 'package:opennutritracker/generated/l10n.dart';

const _android = 'android/app/src/main';

void main() {
  testWidgets('shows the whole policy, without its markup', (tester) async {
    tester.view.physicalSize = const Size(1080, 40000);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: S.localizationsDelegates,
        home: PrivacyPolicyScreen(),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Health Connect'), findsOneWidget);
    expect(find.textContaining('support@tapinfit.in'), findsOneWidget);
    expect(find.textContaining(RegExp('^(# |- )')), findsNothing);
  });

  test("it is tapIn's own", () {
    final policy = File(PrivacyPolicyScreen.assetPath).readAsStringSync();
    expect(policy, isNot(contains('OpenNutriTracker')));
    expect(policy, isNot(contains('iubenda')));
    for (final name in [
      'Open Food Facts',
      'OpenAI',
      'Anthropic',
      'OpenRouter',
      'ML Kit',
      'Health Connect',
    ]) {
      expect(policy, contains(name));
    }
  });

  test('Health Connect opens the same file, on its own screen', () {
    final manifest = File('$_android/AndroidManifest.xml').readAsStringSync();
    final activity = File(
      '$_android/kotlin/com/tapin/app/PrivacyPolicyActivity.kt',
    ).readAsStringSync();
    expect(
      activity,
      contains('flutter_assets/${PrivacyPolicyScreen.assetPath}'),
    );
    String block(String from, String to) {
      final start = manifest.indexOf(from);
      return manifest.substring(start, manifest.indexOf(to, start));
    }

    expect(
      block('android:name=".PrivacyPolicyActivity"', '</activity>'),
      contains('androidx.health.ACTION_SHOW_PERMISSIONS_RATIONALE'),
    );
    final alias = block('"ViewPermissionUsageActivity"', '</activity-alias>');
    expect(alias, contains('android:targetActivity=".PrivacyPolicyActivity"'));
    expect(alias, contains('android.intent.action.VIEW_PERMISSION_USAGE'));
  });

  test('no exact alarm permission that Play restricts', () {
    final manifest = File('$_android/AndroidManifest.xml').readAsStringSync();
    expect(manifest, isNot(contains('permission.USE_EXACT_ALARM')));
  });
}

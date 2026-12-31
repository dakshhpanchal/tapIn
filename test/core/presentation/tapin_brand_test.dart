import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/presentation/splash_screen.dart';
import 'package:opennutritracker/core/presentation/widgets/tapin_logo.dart';
import 'package:opennutritracker/core/styles/accent_colors.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/app_theme.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';

void main() {
  test('the default accent is the orange of the mark', () {
    expect(AppPalette.baseLight.accent, TapInLogo.orange);
    expect(AppPalette.baseDark.accent, TapInLogo.orange);
  });

  test('accent text is readable on every surface, whatever the accent', () {
    for (final base in [AppPalette.baseLight, AppPalette.baseDark]) {
      for (final palette in [
        base,
        for (final c in accentPresetColors) base.withAccent(c),
      ]) {
        final scheme = palette.colorScheme;
        for (final surface in [
          palette.canvas,
          palette.surface,
          palette.surfaceMuted,
        ]) {
          expect(
            contrastRatio(scheme.primaryText, surface),
            greaterThanOrEqualTo(4.4),
            reason: '${palette.accent} on $surface',
          );
        }
      }
      expect(contrastRatio(base.onAccent, base.accent), greaterThan(4.5));
    }
  });

  for (final brightness in Brightness.values) {
    testWidgets('the splash joins the mark on the ${brightness.name} '
        'background and moves on', (tester) async {
      final palette = brightness == Brightness.light
          ? AppPalette.baseLight
          : AppPalette.baseDark;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(palette),
          home: const SplashScreen(userInitialized: false),
          routes: {
            NavigationOptions.onboardingRoute: (_) => const Text('welcome'),
          },
        ),
      );
      final left = brightness == Brightness.light
          ? TapInLogo.black
          : Colors.white;
      expect(find.byType(TapInLogo), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 260));
      await tester.pump(const Duration(milliseconds: 1190));
      expect(
        find.byType(TapInLogo),
        paints
          ..path(color: left)
          ..path(color: TapInLogo.orange),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('welcome'), findsOneWidget);
    });
  }

  test('no part of the old logo is left', () {
    final res = Directory('android/app/src/main/res');
    final names = [
      for (final f in [
        ...res.listSync(recursive: true),
        ...Directory('assets/icon').listSync(),
      ])
        f.uri.pathSegments.last,
    ];
    expect(names, isNot(contains('splash_tapin.png')));
    expect(names, isNot(contains('ic_launcher_foreground.png')));
    expect(names.where((n) => n.startsWith('tapin_')), isEmpty);
  });
}

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';

/// Friendly, highly readable type. Nunito carries everything — rounded enough to
/// feel warm, calm enough to stay legible in dense lists. Heavy weights give the
/// hero numbers presence without needing a separate display face.
TextTheme appTextTheme(AppPalette p) {
  const f = 'Nunito';
  TextStyle s(double size, FontWeight w, {double spacing = 0, Color? color}) =>
      TextStyle(fontFamily: f, fontSize: size, fontWeight: w, letterSpacing: spacing, color: color ?? p.textStrong);
  return TextTheme(
    displayLarge: s(57, FontWeight.w800, spacing: -1),
    displayMedium: s(45, FontWeight.w800, spacing: -0.5),
    displaySmall: s(36, FontWeight.w800),
    headlineLarge: s(32, FontWeight.w800),
    headlineMedium: s(28, FontWeight.w700),
    headlineSmall: s(23, FontWeight.w700),
    titleLarge: s(21, FontWeight.w700),
    titleMedium: s(16, FontWeight.w700),
    titleSmall: s(14, FontWeight.w600),
    bodyLarge: s(16, FontWeight.w500),
    bodyMedium: s(14, FontWeight.w500),
    bodySmall: s(12.5, FontWeight.w500, color: p.textMuted),
    labelLarge: s(15, FontWeight.w700),
    labelMedium: s(13, FontWeight.w700),
    labelSmall: s(11.5, FontWeight.w700, color: p.textMuted),
  );
}

/// Builds the friendly-flat [ThemeData] for a palette. Component themes carry
/// the rounded shapes and flat surfaces so the look propagates app-wide; depth
/// lives in the [AppCard] widget rather than in heavy elevation here.
ThemeData buildAppTheme(AppPalette p) {
  final scheme = p.colorScheme;
  final text = appTextTheme(p);
  const pill = StadiumBorder();
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.canvas,
    textTheme: text,
    splashFactory: InkSparkle.splashFactory,
    cardTheme: CardThemeData(
      color: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: Dimens.borderRadiusL,
        side: BorderSide(color: p.border, width: Dimens.hairline),
      ),
      margin: EdgeInsets.zero,
    ),
    appBarTheme: AppBarThemeData(
      backgroundColor: p.canvas,
      surfaceTintColor: Colors.transparent,
      foregroundColor: p.textStrong,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      // The back arrow already has room around it.
      titleSpacing: 4,
      leadingWidth: 48,
      titleTextStyle: text.headlineSmall,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.surface,
      indicatorColor: p.accent.withValues(alpha: 0.16),
      elevation: 0,
      height: 72,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      indicatorShape: pill,
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: p.accent,
      foregroundColor: p.onAccent,
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(22))),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.accent,
        foregroundColor: p.onAccent,
        minimumSize: const Size(64, Dimens.minTouchTarget),
        shape: pill,
        textStyle: text.labelLarge,
        elevation: 0,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: scheme.primaryText,
        textStyle: text.labelLarge,
        shape: pill,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(foregroundColor: scheme.primaryText),
    ),
    tabBarTheme: TabBarThemeData(labelColor: scheme.primaryText),
    inputDecorationTheme: InputDecorationThemeData(
      errorMaxLines: 3,
      helperMaxLines: 3,
      filled: true,
      fillColor: p.surfaceMuted,
      contentPadding: const EdgeInsets.symmetric(horizontal: Dimens.spacing16, vertical: Dimens.spacing12),
      // Filled fields without an outline. An underline-type border keeps the
      // floating label inside the field instead of straddling its top edge.
      border: const UnderlineInputBorder(borderRadius: Dimens.borderRadiusM, borderSide: BorderSide.none),
      enabledBorder: const UnderlineInputBorder(borderRadius: Dimens.borderRadiusM, borderSide: BorderSide.none),
      floatingLabelStyle: WidgetStateTextStyle.resolveWith(
        (states) => TextStyle(
          color: states.contains(WidgetState.error)
              ? scheme.error
              : states.contains(WidgetState.focused)
              ? scheme.primaryText
              : p.textMuted,
        ),
      ),
      focusedBorder: UnderlineInputBorder(
        borderRadius: Dimens.borderRadiusM,
        borderSide: BorderSide(color: p.accent, width: 2),
      ),
    ),
    // Every segmented control (New food mode, form view, units) looks alike:
    // no check mark, a hairline outline and a soft selected fill.
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        // Flutter drops the space above and below at large text, where a
        // label on two lines then touches the outline.
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 10, vertical: Dimens.spacing8),
        ),
        side: WidgetStatePropertyAll(
          BorderSide(color: p.border, width: Dimens.hairline),
        ),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? p.accent.withValues(alpha: 0.2)
              : Colors.transparent,
        ),
        foregroundColor: WidgetStatePropertyAll(p.textStrong),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      // The chosen one is tinted and outlined in the accent; it used to be
      // the same grey as the rest.
      color: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? Color.alphaBlend(p.accent.withValues(alpha: 0.2), p.surface)
            : p.surfaceMuted,
      ),
      side: WidgetStateBorderSide.resolveWith(
        (states) => BorderSide(
          color: states.contains(WidgetState.selected)
              ? p.accent
              : p.surfaceMuted,
          width: 1.5,
        ),
      ),
      secondaryLabelStyle: text.labelLarge?.copyWith(color: p.textStrong),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: Dimens.borderRadiusL),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
    ),
    listTileTheme: const ListTileThemeData(shape: RoundedRectangleBorder(borderRadius: Dimens.borderRadiusM)),
    // A rounded message in the app's own colours, above the + button.
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.surfaceMuted,
      contentTextStyle: text.bodyMedium?.copyWith(color: p.textStrong),
      actionTextColor: scheme.primaryText,
      closeIconColor: p.textStrong,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: Dimens.borderRadiusM,
        side: BorderSide(color: p.border),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Dimens.radiusXL)),
      ),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.fuchsia: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      },
    ),
  );
}

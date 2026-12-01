// Ported from Loop Habit Tracker 2.3.1 (https://github.com/iSoron/uhabits),
// copyright (C) Alinson Santos Xavier and contributors, GPL-3.0-or-later.

import 'package:flutter/material.dart';

/// Loop's greys, from what is nearest the background to what is furthest.
class LoopColors {
  final Color contrast0;
  final Color contrast20;
  final Color contrast40;
  final Color contrast60;
  final Color contrast80;
  final Color contrast100;
  final Color card;
  final Color header;
  final Color window;
  final Color highlighted;
  final Color accent;
  final bool dark;

  const LoopColors._({
    required this.contrast0,
    required this.contrast20,
    required this.contrast40,
    required this.contrast60,
    required this.contrast80,
    required this.contrast100,
    required this.card,
    required this.header,
    required this.window,
    required this.highlighted,
    required this.accent,
    required this.dark,
  });

  static const _light = LoopColors._(
    contrast0: Color(0xFFFFFFFF),
    contrast20: Color(0xFFE0E0E0),
    contrast40: Color(0xFFD8D8D8),
    contrast60: Color(0xFF9E9E9E),
    contrast80: Color(0xFF616161),
    contrast100: Color(0xFF424242),
    card: Color(0xFFFAFAFA),
    header: Color(0xFFEEEEEE),
    window: Color(0xFFEEEEEE),
    highlighted: Color(0xFFF5F5F5),
    accent: Color(0xFF1565C0),
    dark: false,
  );
  static const _dark = LoopColors._(
    contrast0: Color(0xFF212121),
    contrast20: Color(0xFF424242),
    contrast40: Color(0xFF525252),
    contrast60: Color(0xFF9E9E9E),
    contrast80: Color(0xFFE0E0E0),
    contrast100: Color(0xFFF5F5F5),
    card: Color(0xFF303030),
    header: Color(0xFF212121),
    window: Color(0xFF212121),
    highlighted: Color(0xFF424242),
    accent: Color(0xFF64B5F6),
    dark: true,
  );

  static LoopColors of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? _dark : _light;
}

/// Loop's look in tapIn's font, its menus and dialogs too. The bar at the top
/// is tapIn's own.
class LoopTheme extends StatelessWidget {
  final WidgetBuilder builder;

  const LoopTheme({super.key, required this.builder});

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final c = LoopColors.of(context);
    const square = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(4)),
    );
    OutlineInputBorder box(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: BorderSide(color: color, width: width),
        );
    final text = base.textTheme.apply(
      bodyColor: c.contrast100,
      displayColor: c.contrast100,
    );
    final scheme = base.colorScheme.copyWith(
      primary: c.accent,
      onPrimary: c.dark ? Colors.black : Colors.white,
      secondary: c.accent,
      surface: c.contrast0,
      onSurface: c.contrast100,
      onSurfaceVariant: c.contrast60,
      surfaceContainerHigh: c.contrast0,
      surfaceContainerHighest: c.contrast20,
      outline: c.contrast60,
      outlineVariant: c.contrast20,
      surfaceTint: Colors.transparent,
    );
    return Theme(
      data: base.copyWith(
        colorScheme: scheme,
        scaffoldBackgroundColor: c.window,
        canvasColor: c.contrast0,
        textTheme: text,
        textSelectionTheme: TextSelectionThemeData(
          cursorColor: c.accent,
          selectionColor: c.accent.withValues(alpha: 0.4),
          selectionHandleColor: c.accent,
        ),
        splashFactory: InkRipple.splashFactory,
        splashColor: c.dark ? const Color(0x33FFFFFF) : const Color(0x1F000000),
        highlightColor: c.dark
            ? const Color(0x14FFFFFF)
            : const Color(0x0A000000),
        dividerTheme: DividerThemeData(color: c.contrast20),
        dialogTheme: DialogThemeData(
          backgroundColor: c.contrast0,
          surfaceTintColor: Colors.transparent,
          shape: square,
          titleTextStyle: text.titleLarge,
          contentTextStyle: text.bodyMedium,
        ),
        popupMenuTheme: PopupMenuThemeData(
          color: c.contrast0,
          surfaceTintColor: Colors.transparent,
          shape: square,
          textStyle: text.bodyLarge,
          labelTextStyle: WidgetStatePropertyAll(text.bodyLarge),
        ),
        inputDecorationTheme: InputDecorationThemeData(
          filled: false,
          contentPadding: const EdgeInsets.all(16),
          border: box(c.contrast20),
          enabledBorder: box(c.contrast20),
          focusedBorder: box(c.contrast60),
          errorBorder: box(scheme.error),
          focusedErrorBorder: box(scheme.error, 2),
          labelStyle: text.bodyLarge?.copyWith(color: c.contrast100),
          floatingLabelStyle: text.bodyLarge?.copyWith(color: c.contrast100),
          hintStyle: text.bodyLarge?.copyWith(color: c.contrast60),
          suffixIconColor: c.contrast60,
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: c.accent,
            shape: square,
            textStyle: text.labelLarge,
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.transparent,
            foregroundColor: c.accent,
            disabledBackgroundColor: Colors.transparent,
            elevation: 0,
            minimumSize: const Size(64, 48),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            shape: square,
            textStyle: text.labelLarge,
          ),
        ),
        listTileTheme: ListTileThemeData(
          textColor: c.contrast100,
          iconColor: c.contrast60,
          titleTextStyle: text.bodyLarge,
          subtitleTextStyle: text.bodyMedium?.copyWith(color: c.contrast60),
        ),
        iconTheme: IconThemeData(color: c.contrast60),
      ),
      child: Builder(builder: builder),
    );
  }
}

/// The icons Loop writes its days with.
abstract final class HabitGlyph {
  static const family = 'HabitIcons';
  static const check = '';
  static const times = '';
  static const skip = '';
  static const question = '';
  static const calendar = '';
  static const bell = '';
  static const up = '';
  static const down = '';
}

class GlyphText extends StatelessWidget {
  final String glyph;
  final Color color;
  final double size;

  const GlyphText(this.glyph, {super.key, required this.color, this.size = 14});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Text(
      glyph,
      style: TextStyle(
        fontFamily: HabitGlyph.family,
        fontSize: size,
        color: color,
        height: 1,
      ),
    ),
  );
}

/// Text for painters. Laid out once and kept, since the same few numbers and
/// names are drawn over and over.
abstract final class TextInk {
  static final _kept = <Object, TextPainter>{};

  static TextPainter lay(
    String text,
    double size,
    Color color, {
    String family = 'Nunito',
    FontWeight weight = FontWeight.w500,
    double? stroke,
  }) {
    final key = (text, size, color, family, weight, stroke);
    final known = _kept[key];
    if (known != null) return known;
    if (_kept.length > 1500) _kept.clear();
    final fill = stroke == null
        ? null
        : (Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke
            ..color = color);
    return _kept[key] = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: family,
          fontSize: size,
          fontWeight: weight,
          color: fill == null ? color : null,
          foreground: fill,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
  }

  /// Draws [text] with its middle at [at].
  static void centred(Canvas canvas, TextPainter text, Offset at) =>
      text.paint(canvas, at - Offset(text.width / 2, text.height / 2));
}

/// [size] for a phone set to larger text, as far as a fixed place allows.
double spOf(BuildContext context, double size) =>
    MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4).scale(size);

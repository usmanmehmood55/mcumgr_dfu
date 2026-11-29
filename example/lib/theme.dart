import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// The 4 dp spacing scale.
abstract final class Space {
  static const xs = 4.0, s = 8.0, m = 12.0, l = 16.0, xl = 24.0, xxl = 32.0, xxxl = 48.0;
}

/// Material window size classes.
enum WindowSize {
  compact,
  medium,
  expanded;

  static WindowSize of(double width) => width < 600
      ? compact
      : width < 840
      ? medium
      : expanded;
}

/// Landscape phones and short windows: a stack leaves no room for the step.
bool isShort(BuildContext context) => MediaQuery.sizeOf(context).height < 480;

/// Text large enough that pinned controls would crowd out the content.
bool hasLargeText(BuildContext context) => MediaQuery.textScalerOf(context).scale(16) > 22;

/// Black, white and one accent: Yale Blue in light mode, Stormy Teal in dark.
/// Solid accent ([ColorScheme.primaryContainer]) is the main button and the
/// image on its way to the device; its tint ([ColorScheme.secondaryContainer])
/// is what is settled. [ColorScheme.primary] is the accent as text, which dark
/// mode needs lighter. Red only means failure.
ColorScheme _colorScheme(Brightness brightness, bool highContrast) {
  final dark = brightness == Brightness.dark;
  final base = ColorScheme.fromSeed(
    seedColor: dark ? const Color(0xFF3C6E71) : const Color(0xFF284B63),
    brightness: brightness,
    contrastLevel: highContrast ? 1 : 0,
  );
  final scheme = dark
      ? base.copyWith(
          primary: const Color(0xFF8CC7CA),
          onPrimary: const Color(0xFF06292B),
          primaryContainer: const Color(0xFF3C6E71),
          onPrimaryContainer: Colors.white,
          secondaryContainer: const Color(0xFF1D3739),
          onSecondaryContainer: const Color(0xFFB5E2E4),
          surface: const Color(0xFF090909),
          surfaceContainerLow: const Color(0xFF141516),
          surfaceContainer: const Color(0xFF1A1C1D),
          surfaceContainerHigh: const Color(0xFF232627),
          surfaceContainerHighest: const Color(0xFF2E3233),
          onSurface: Colors.white,
          onSurfaceVariant: const Color(0xFFC4C7C8),
          outline: const Color(0xFF8A8F91),
          outlineVariant: const Color(0xFF3F4446),
        )
      : base.copyWith(
          primary: const Color(0xFF284B63),
          onPrimary: Colors.white,
          primaryContainer: const Color(0xFF284B63),
          onPrimaryContainer: Colors.white,
          secondaryContainer: const Color(0xFFD3E2ED),
          onSecondaryContainer: const Color(0xFF1B374A),
          surface: Colors.white,
          surfaceContainerLow: const Color(0xFFF5F6F6),
          surfaceContainer: const Color(0xFFEEEFEF),
          surfaceContainerHigh: const Color(0xFFE7E9E9),
          surfaceContainerHighest: const Color(0xFFDFE2E2),
          onSurface: const Color(0xFF090909),
          onSurfaceVariant: const Color(0xFF43484A),
          outline: const Color(0xFF737879),
          outlineVariant: const Color(0xFFC9CCCC),
        );
  if (!highContrast) return scheme;
  return dark
      ? scheme.copyWith(
          primary: const Color(0xFFC9EFF1),
          onPrimary: Colors.black,
          primaryContainer: const Color(0xFFA6DADD),
          onPrimaryContainer: Colors.black,
          onSecondaryContainer: Colors.white,
          surface: Colors.black,
          onSurfaceVariant: Colors.white,
          outline: Colors.white,
          outlineVariant: const Color(0xFFB9BDBE),
        )
      : scheme.copyWith(
          primary: const Color(0xFF142F42),
          primaryContainer: const Color(0xFF142F42),
          onSecondaryContainer: Colors.black,
          onSurface: Colors.black,
          onSurfaceVariant: Colors.black,
          outline: const Color(0xFF2A2E30),
          outlineVariant: const Color(0xFF555A5C),
        );
}

/// Material 3 Expressive theme. Buttons are round at rest and square up
/// while pressed, the shape morph Expressive uses for press feedback.
ThemeData buildTheme(Brightness brightness, {bool highContrast = false}) {
  final scheme = _colorScheme(brightness, highContrast);
  final buttons = ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
    shape: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.pressed)
          ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))
          : const StadiumBorder(),
    ),
  );
  return ThemeData(
    colorScheme: scheme,
    fontFamily: kIsWeb ? 'Roboto Web' : null,
    textTheme: _appleFont ? _appleTracking : null,
    filledButtonTheme: FilledButtonThemeData(
      style: buttons.copyWith(
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled) ? null : scheme.primaryContainer,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled) ? null : scheme.onPrimaryContainer,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(style: buttons),
    textButtonTheme: TextButtonThemeData(style: buttons),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    expansionTileTheme: ExpansionTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      collapsedShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    // ignore: deprecated_member_use
    progressIndicatorTheme: const ProgressIndicatorThemeData(year2023: false),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

/// Whether text is set in San Francisco, which isn't available on the web.
bool get _appleFont => !kIsWeb && (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS);

/// Apple's tracking for the sizes of the Material type scale: SF Pro Display
/// from 20 up, SF Pro Text below. Material's own is made for Roboto.
const _appleTracking = TextTheme(
  displayLarge: TextStyle(letterSpacing: 0),
  headlineMedium: TextStyle(letterSpacing: 0.36),
  headlineSmall: TextStyle(letterSpacing: 0.36),
  titleLarge: TextStyle(letterSpacing: 0.35),
  titleMedium: TextStyle(letterSpacing: -0.31),
  titleSmall: TextStyle(letterSpacing: -0.15),
  bodyLarge: TextStyle(letterSpacing: -0.31),
  bodyMedium: TextStyle(letterSpacing: -0.15),
  bodySmall: TextStyle(letterSpacing: 0),
  labelLarge: TextStyle(letterSpacing: -0.15),
  labelMedium: TextStyle(letterSpacing: 0),
  labelSmall: TextStyle(letterSpacing: 0.06),
);

/// The medium (56 dp) button size, for a step's primary action.
ButtonStyle mediumButton(BuildContext context) => ButtonStyle(
  minimumSize: const WidgetStatePropertyAll(Size(64, 56)),
  padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: Space.xl)),
  textStyle: WidgetStatePropertyAll(Theme.of(context).textTheme.titleMedium),
  iconSize: const WidgetStatePropertyAll(24),
  shape: WidgetStateProperty.resolveWith(
    (states) => states.contains(WidgetState.pressed)
        ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))
        : const StadiumBorder(),
  ),
);

/// Hashes and byte counts, which read better at fixed width.
const monospace = TextStyle(fontFamily: 'monospace', fontFamilyFallback: ['Menlo', 'Roboto Mono', 'Consolas']);

const tabular = [FontFeature.tabularFigures()];

/// Whether a step's main button takes the keyboard focus. Not on touch
/// platforms, where it would move the screen reader.
bool get focusesPrimary => switch (defaultTargetPlatform) {
  TargetPlatform.macOS || TargetPlatform.windows || TargetPlatform.linux => true,
  _ => false,
};

/// Fast at first and settling slowly, for things that arrive.
const settle = Cubic(0.23, 1, 0.32, 1);

/// Whether to leave out movement. iOS reports Reduce Motion on its own; other
/// platforms report that animations are off.
bool reducesMotion(BuildContext context) => MediaQuery.disableAnimationsOf(context) || MediaQuery.reduceMotionOf(context);

/// Animation length, or zero when the system asks for less motion.
Duration motion(BuildContext context, int milliseconds) =>
    reducesMotion(context) ? Duration.zero : Duration(milliseconds: milliseconds);

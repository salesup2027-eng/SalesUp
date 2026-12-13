import 'package:flutter/material.dart';

/// SalesUp brand tokens (see docs/BRANDING.md and the SalesUp brand design
/// system). Widgets read colours from the theme; these constants are only
/// for the few brand graphics the theme has no role for (logo, hero card).
abstract final class Brand {
  // Light theme
  static const green = Color(0xFF0B6E4F); // brand
  static const greenStrong = Color(0xFF084E38); // brand-strong
  static const mint = Color(0xFFE8F3EE); // brand-tint
  static const amber = Color(0xFFE8A317); // growth (graphics only)
  static const amberText = Color(0xFF8A5A00); // growth-text
  static const ink = Color(0xFF0F1F1A);
  static const inkMuted = Color(0xFF43524C);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceAlt = Color(0xFFF4F7F5); // page background
  static const border = Color(0xFFC3D3CB);
  static const danger = Color(0xFFB3261E);

  // Dark theme
  static const greenDark = Color(0xFF3DBE8B);
  static const greenStrongDark = Color(0xFF6FD3A9);
  static const mintDark = Color(0xFF12291F);
  static const amberDark = Color(0xFFF2B640);
  static const inkDark = Color(0xFFEAF2EE);
  static const inkMutedDark = Color(0xFFA9BAB2);
  static const surfaceDark = Color(0xFF0F1A16); // page background
  static const surfaceAltDark = Color(0xFF16231E); // cards
  static const borderDark = Color(0xFF2F443B);
  static const dangerDark = Color(0xFFFF8A80);
}

/// Spacing scale (dp).
abstract final class Space {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
}

/// Corner radii (dp): controls 12, cards and sheets 20.
abstract final class Radii {
  static const control = 12.0;
  static const card = 20.0;
  static const controlAll = BorderRadius.all(Radius.circular(control));
  static const cardAll = BorderRadius.all(Radius.circular(card));
}

/// The only gradient in the app: the Home summary card.
const heroGradient = LinearGradient(
  begin: AlignmentDirectional.topStart,
  end: AlignmentDirectional.bottomEnd,
  colors: [Brand.green, Brand.greenStrong],
);

/// Text on the hero card (white in both themes).
const onHero = Colors.white;

/// Bundled font families (assets/fonts, declared in pubspec.yaml).
/// Inter and Space Grotesk are variable fonts: weights are also set through
/// the 'wght' axis.
const fontText = 'Inter';
const fontDisplay = 'SpaceGrotesk';
const fontArabic = 'IBMPlexSansArabic';
const _fallback = [fontArabic, 'sans-serif'];

/// Same style with tabular (fixed-width) figures, for every number.
TextStyle tabular(TextStyle? s) => (s ?? const TextStyle())
    .copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

/// Light tint of the danger colour, behind OVERDUE labels and chips.
Color dangerTint(ColorScheme scheme) => scheme.error.withValues(alpha: 0.12);

TextStyle? _latin(TextStyle? s, String family) {
  if (s == null) return null;
  final weight = s.fontWeight ?? FontWeight.w400;
  return s.copyWith(
    fontFamily: family,
    fontFamilyFallback: _fallback,
    fontVariations: [FontVariation('wght', weight.value.toDouble())],
  );
}

TextStyle? _arabic(TextStyle? s, {required bool title}) {
  if (s == null) return null;
  return s.copyWith(
    fontFamily: fontArabic,
    fontFamilyFallback: const ['sans-serif'],
    fontSize: title ? s.fontSize : (s.fontSize ?? 14) + 1,
    height: title ? 1.4 : 1.6,
    letterSpacing: 0,
  );
}

TextTheme _textTheme(TextTheme b, {required bool arabic}) {
  TextStyle? display(TextStyle? s, [FontWeight? w]) {
    final t = w == null ? s : s?.copyWith(fontWeight: w);
    return arabic ? _arabic(t, title: true) : _latin(t, fontDisplay);
  }

  TextStyle? text(TextStyle? s, [FontWeight? w]) {
    final t = w == null ? s : s?.copyWith(fontWeight: w);
    return arabic ? _arabic(t, title: false) : _latin(t, fontText);
  }

  return b.copyWith(
    displayLarge: display(b.displayLarge),
    displayMedium: display(b.displayMedium),
    displaySmall: display(b.displaySmall, FontWeight.w700),
    headlineLarge: display(b.headlineLarge, FontWeight.w700),
    headlineMedium: display(b.headlineMedium, FontWeight.w700),
    headlineSmall: display(b.headlineSmall, FontWeight.w600),
    titleLarge: display(b.titleLarge, FontWeight.w600),
    titleMedium: text(b.titleMedium, FontWeight.w600),
    titleSmall: text(b.titleSmall, FontWeight.w600),
    bodyLarge: text(b.bodyLarge),
    bodyMedium: text(b.bodyMedium),
    bodySmall: text(b.bodySmall),
    labelLarge: text(b.labelLarge, FontWeight.w600),
    labelMedium: text(b.labelMedium, FontWeight.w500),
    labelSmall: text(b.labelSmall, FontWeight.w500),
  );
}

/// The app theme. [arabic] switches every style to IBM Plex Sans Arabic
/// with Arabic sizes and line heights.
ThemeData buildTheme(Brightness brightness, {bool arabic = false}) {
  final dark = brightness == Brightness.dark;
  final card = dark ? Brand.surfaceAltDark : Brand.surface;
  final scheme = ColorScheme.fromSeed(
    seedColor: Brand.green,
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
  ).copyWith(
    primary: dark ? Brand.greenDark : Brand.green,
    // White on #3DBE8B fails contrast: dark theme uses ink on primary.
    onPrimary: dark ? Brand.ink : Colors.white,
    primaryContainer: dark ? Brand.mintDark : Brand.mint,
    onPrimaryContainer: dark ? Brand.greenStrongDark : Brand.greenStrong,
    secondaryContainer: dark ? Brand.mintDark : Brand.mint,
    onSecondaryContainer: dark ? Brand.greenStrongDark : Brand.greenStrong,
    tertiary: dark ? Brand.amberDark : Brand.amberText,
    error: dark ? Brand.dangerDark : Brand.danger,
    onError: dark ? const Color(0xFF2B0A08) : Colors.white,
    surface: dark ? Brand.surfaceDark : Brand.surfaceAlt,
    surfaceContainerLowest: card,
    surfaceContainerLow: card,
    onSurface: dark ? Brand.inkDark : Brand.ink,
    onSurfaceVariant: dark ? Brand.inkMutedDark : Brand.inkMuted,
    outline: dark ? Brand.inkMutedDark : Brand.inkMuted,
    outlineVariant: dark ? Brand.borderDark : Brand.border,
  );

  final base = ThemeData(brightness: brightness, useMaterial3: true);
  final textTheme = _textTheme(base.textTheme, arabic: arabic);

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    fontFamily: arabic ? fontArabic : fontText,
    fontFamilyFallback: arabic ? const ['sans-serif'] : _fallback,
    textTheme: textTheme,
    appBarTheme: AppBarThemeData(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      titleTextStyle: textTheme.titleLarge
          ?.copyWith(fontWeight: FontWeight.w700, color: scheme.onSurface),
    ),
    cardTheme: CardThemeData(
      color: card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: Radii.cardAll,
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: Radii.controlAll,
        side: BorderSide(color: scheme.outlineVariant),
      ),
      selectedColor: scheme.primaryContainer,
      checkmarkColor: scheme.onPrimaryContainer,
      labelStyle: textTheme.labelLarge,
      padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 6),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: card,
      indicatorColor: scheme.primaryContainer,
      indicatorShape: const RoundedRectangleBorder(borderRadius: Radii.controlAll),
      height: 80,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: Radii.controlAll),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: const RoundedRectangleBorder(borderRadius: Radii.controlAll),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: const RoundedRectangleBorder(borderRadius: Radii.controlAll),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      shape: const CircleBorder(),
      sizeConstraints: const BoxConstraints.tightFor(width: 64, height: 64),
      iconSize: 30,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: const RoundedRectangleBorder(borderRadius: Radii.controlAll),
        selectedBackgroundColor: scheme.primaryContainer,
        selectedForegroundColor: scheme.onPrimaryContainer,
      ),
    ),
    searchBarTheme: SearchBarThemeData(
      backgroundColor: WidgetStatePropertyAll(card),
      elevation: const WidgetStatePropertyAll(0),
      side: WidgetStatePropertyAll(BorderSide(color: scheme.outlineVariant)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: card,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(Radii.card)),
      ),
    ),
    dialogTheme: const DialogThemeData(
      shape: RoundedRectangleBorder(borderRadius: Radii.cardAll),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
    listTileTheme: const ListTileThemeData(
      contentPadding: EdgeInsetsDirectional.only(start: 16, end: 12),
    ),
  );
}

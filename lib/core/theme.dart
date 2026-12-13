import 'package:flutter/material.dart';

/// SalesUp brand tokens (see the SalesUp brand design system).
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
  static const surfaceAlt = Color(0xFFF4F7F5);
  static const border = Color(0xFFC3D3CB);
  static const danger = Color(0xFFB3261E);

  // Dark theme
  static const greenDark = Color(0xFF3DBE8B);
  static const greenStrongDark = Color(0xFF6FD3A9);
  static const mintDark = Color(0xFF12291F);
  static const amberDark = Color(0xFFF2B640);
  static const inkDark = Color(0xFFEAF2EE);
  static const inkMutedDark = Color(0xFFA9BAB2);
  static const surfaceDark = Color(0xFF0F1A16);
  static const surfaceAltDark = Color(0xFF16231E);
  static const borderDark = Color(0xFF2F443B);
  static const dangerDark = Color(0xFFFF8A80);
}

/// Bundled font families (fetched by tool/fetch_fonts.sh, declared in
/// pubspec.yaml). Inter and Space Grotesk are variable fonts, so weights are
/// set through the 'wght' axis as well as fontWeight.
const fontText = 'Inter';
const fontDisplay = 'SpaceGrotesk';
const fontArabic = 'IBMPlexSansArabic';
const _fallback = [fontArabic, 'sans-serif'];

TextStyle? _styled(TextStyle? s, String family) {
  if (s == null) return null;
  final weight = s.fontWeight ?? FontWeight.w400;
  return s.copyWith(
    fontFamily: family,
    fontFamilyFallback: _fallback,
    fontVariations: [FontVariation('wght', weight.value.toDouble())],
  );
}

TextTheme _textTheme(TextTheme base) => base.copyWith(
      displayLarge: _styled(base.displayLarge, fontDisplay),
      displayMedium: _styled(base.displayMedium, fontDisplay),
      displaySmall: _styled(base.displaySmall, fontDisplay),
      headlineLarge: _styled(
          base.headlineLarge?.copyWith(fontWeight: FontWeight.w700), fontDisplay),
      headlineMedium: _styled(
          base.headlineMedium?.copyWith(fontWeight: FontWeight.w700), fontDisplay),
      headlineSmall: _styled(
          base.headlineSmall?.copyWith(fontWeight: FontWeight.w600), fontDisplay),
      titleLarge: _styled(
          base.titleLarge?.copyWith(fontWeight: FontWeight.w600), fontDisplay),
      titleMedium: _styled(base.titleMedium, fontText),
      titleSmall: _styled(base.titleSmall, fontText),
      bodyLarge: _styled(base.bodyLarge, fontText),
      bodyMedium: _styled(base.bodyMedium, fontText),
      bodySmall: _styled(base.bodySmall, fontText),
      labelLarge: _styled(
          base.labelLarge?.copyWith(fontWeight: FontWeight.w600), fontText),
      labelMedium: _styled(base.labelMedium, fontText),
      labelSmall: _styled(base.labelSmall, fontText),
    );

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: Brand.green,
    brightness: brightness,
  ).copyWith(
    primary: dark ? Brand.greenDark : Brand.green,
    onPrimary: dark ? Brand.surfaceDark : Colors.white,
    primaryContainer: dark ? Brand.mintDark : Brand.mint,
    onPrimaryContainer: dark ? Brand.greenStrongDark : Brand.greenStrong,
    secondaryContainer: dark ? Brand.mintDark : Brand.mint,
    onSecondaryContainer: dark ? Brand.greenStrongDark : Brand.greenStrong,
    tertiary: dark ? Brand.amberDark : Brand.amberText,
    error: dark ? Brand.dangerDark : Brand.danger,
    onError: dark ? const Color(0xFF2B0A08) : Colors.white,
    surface: dark ? Brand.surfaceDark : Brand.surface,
    onSurface: dark ? Brand.inkDark : Brand.ink,
    onSurfaceVariant: dark ? Brand.inkMutedDark : Brand.inkMuted,
    outline: dark ? Brand.inkMutedDark : Brand.inkMuted,
    outlineVariant: dark ? Brand.borderDark : Brand.border,
  );

  const radiusMd = BorderRadius.all(Radius.circular(12));
  const radiusLg = BorderRadius.all(Radius.circular(20));
  final base = ThemeData(brightness: brightness, useMaterial3: true);

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? Brand.surfaceAltDark : Brand.surfaceAlt,
    fontFamily: fontText,
    fontFamilyFallback: _fallback,
    textTheme: _textTheme(base.textTheme),
    appBarTheme: AppBarThemeData(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: _styled(
        base.textTheme.titleLarge
            ?.copyWith(fontWeight: FontWeight.w700, color: scheme.onSurface),
        fontDisplay,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surface,
      indicatorColor: scheme.primaryContainer,
      indicatorShape: const RoundedRectangleBorder(borderRadius: radiusMd),
      height: 72,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: radiusMd),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: const RoundedRectangleBorder(borderRadius: radiusMd),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: const RoundedRectangleBorder(borderRadius: radiusMd),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16))),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        minimumSize: const Size(48, 56),
        shape: const RoundedRectangleBorder(borderRadius: radiusMd),
      ),
    ),
    searchBarTheme: SearchBarThemeData(
      backgroundColor: WidgetStatePropertyAll(
          dark ? Brand.surfaceAltDark : Brand.surfaceAlt),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
    dialogTheme: const DialogThemeData(
      shape: RoundedRectangleBorder(borderRadius: radiusLg),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
    listTileTheme: const ListTileThemeData(
      contentPadding: EdgeInsetsDirectional.only(start: 16, end: 12),
    ),
  );
}

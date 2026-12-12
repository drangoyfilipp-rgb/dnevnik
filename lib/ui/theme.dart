import 'package:flutter/material.dart';

double contrastRatio(Color a, Color b) {
  final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

Color readableOn(Color background, {Color? preferred}) {
  if (preferred != null && contrastRatio(preferred, background) >= 4.5) return preferred;
  return contrastRatio(Colors.black, background) >= contrastRatio(Colors.white, background)
      ? Colors.black
      : Colors.white;
}

Color tintSurface(ColorScheme scheme, Color tint) =>
    Color.alphaBlend(tint.withValues(alpha: 0.13), scheme.surfaceContainerLow);

/// Semantic colours the Material scheme has no slot for: mark colours, the hero
/// gradient and accents. Falls back to a scheme-derived palette when a widget is
/// rendered without the app theme (for example in widget tests).
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.mark5,
    required this.mark4,
    required this.mark3,
    required this.mark2,
    required this.muted,
    required this.hero,
    required this.success,
    required this.warning,
  });

  final Color mark5;
  final Color mark4;
  final Color mark3;
  final Color mark2;
  final Color muted;
  final List<Color> hero;
  final Color success;
  final Color warning;

  factory AppPalette.fromScheme(ColorScheme c) {
    final dark = c.brightness == Brightness.dark;
    final end = Color.lerp(c.primary, c.tertiary, 0.62)!;
    final ink = readableOn(c.primary);
    final blend = contrastRatio(ink, end) >= 4.5 && contrastRatio(ink, Color.lerp(c.primary, end, 0.5)!) >= 4.5
        ? end
        : c.primary;
    return AppPalette(
      mark5: dark ? const Color(0xFF3DD68C) : const Color(0xFF0E9F5B),
      mark4: dark ? const Color(0xFF7AB8FF) : const Color(0xFF1B6EE5),
      mark3: dark ? const Color(0xFFFFBE4D) : const Color(0xFFD17D00),
      mark2: dark ? const Color(0xFFFF8A8A) : const Color(0xFFD93A3F),
      muted: c.onSurfaceVariant,
      hero: [c.primary, blend],
      success: dark ? const Color(0xFF3DD68C) : const Color(0xFF0E9F5B),
      warning: dark ? const Color(0xFFFFBE4D) : const Color(0xFFD17D00),
    );
  }

  static AppPalette of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<AppPalette>() ?? AppPalette.fromScheme(theme.colorScheme);
  }

  /// Tint for a mark: 5 green, 4 blue, 3 amber, below 3 red, non-numeric muted.
  /// Текст поверх градиента [hero]: белый на тёмном, почти чёрный на светлом.
  Color get onHero => readableOn(hero.first);

  Color forMark(int? n) {
    if (n == null) return muted;
    if (n >= 4.5) return mark5;
    if (n >= 3.5) return mark4;
    if (n >= 2.5) return mark3;
    return mark2;
  }

  Color forAverage(double? a) => forMark(a?.round());

  @override
  AppPalette copyWith({
    Color? mark5,
    Color? mark4,
    Color? mark3,
    Color? mark2,
    Color? muted,
    List<Color>? hero,
    Color? success,
    Color? warning,
  }) => AppPalette(
    mark5: mark5 ?? this.mark5,
    mark4: mark4 ?? this.mark4,
    mark3: mark3 ?? this.mark3,
    mark2: mark2 ?? this.mark2,
    muted: muted ?? this.muted,
    hero: hero ?? this.hero,
    success: success ?? this.success,
    warning: warning ?? this.warning,
  );

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    List<Color> lerpList(List<Color> a, List<Color> b) => [
      for (var i = 0; i < a.length; i++) Color.lerp(a[i], b[i.clamp(0, b.length - 1)], t)!,
    ];
    return AppPalette(
      mark5: Color.lerp(mark5, other.mark5, t)!,
      mark4: Color.lerp(mark4, other.mark4, t)!,
      mark3: Color.lerp(mark3, other.mark3, t)!,
      mark2: Color.lerp(mark2, other.mark2, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      hero: lerpList(hero, other.hero),
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
    );
  }
}

ThemeData buildAppTheme(ColorScheme scheme, {required bool compact}) {
  final palette = AppPalette.fromScheme(scheme);
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    brightness: scheme.brightness,
    visualDensity: compact ? VisualDensity.compact : VisualDensity.standard,
  );
  final outline = scheme.outlineVariant.withValues(alpha: 0.45);
  final cardShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(20),
    side: BorderSide(color: outline),
  );
  final text = base.textTheme.copyWith(
    displaySmall: base.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5),
    headlineSmall: base.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.3),
    titleLarge: base.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.2),
    titleMedium: base.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    bodyMedium: base.textTheme.bodyMedium?.copyWith(height: 1.42),
    bodySmall: base.textTheme.bodySmall?.copyWith(fontSize: 13, height: 1.38),
    labelSmall: base.textTheme.labelSmall?.copyWith(fontSize: 12, height: 1.25, fontWeight: FontWeight.w600),
    labelLarge: base.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
  );

  return base.copyWith(
    textTheme: text,
    scaffoldBackgroundColor: scheme.surface,
    canvasColor: scheme.surface,
    extensions: [palette],
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge,
    ),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: cardShape,
      clipBehavior: Clip.antiAlias,
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: compact ? 62 : 70,
      elevation: 0,
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: scheme.secondaryContainer,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStatePropertyAll(text.labelMedium?.copyWith(fontWeight: FontWeight.w600)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: text.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        side: BorderSide(color: outline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        textStyle: text.labelLarge,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        textStyle: WidgetStatePropertyAll(text.labelLarge),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: scheme.surfaceContainerHigh,
      selectedColor: scheme.secondaryContainer,
      side: BorderSide.none,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
      labelStyle: text.labelMedium?.copyWith(fontWeight: FontWeight.w600),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      iconColor: scheme.onSurfaceVariant,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: scheme.inverseSurface,
      contentTextStyle: text.bodyMedium?.copyWith(color: scheme.onInverseSurface),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: scheme.primary, width: 1.4),
      ),
    ),
    dividerTheme: DividerThemeData(color: outline, thickness: 1, space: 1),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: scheme.inverseSurface, borderRadius: BorderRadius.circular(10)),
      textStyle: text.bodySmall?.copyWith(color: scheme.onInverseSurface),
    ),
  );
}

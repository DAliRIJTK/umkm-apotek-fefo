import 'package:flutter/material.dart';

@immutable
class ObatSakuTokens extends ThemeExtension<ObatSakuTokens> {
  final Color background;
  final Color surface;
  final Color surfaceAlt;
  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color accent;
  final Color onAccent;
  final Color accentContainer;
  final Color onAccentContainer;
  final Color warning;
  final Color warningContainer;
  final Color danger;
  final Color onDanger;
  final Color dangerContainer;
  final Color info;
  final Color infoContainer;
  final Color textPrimary;
  final Color textSecondary;
  final Color border;
  final Color controlBorder;

  const ObatSakuTokens({
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.accent,
    required this.onAccent,
    required this.accentContainer,
    required this.onAccentContainer,
    required this.warning,
    required this.warningContainer,
    required this.danger,
    required this.onDanger,
    required this.dangerContainer,
    required this.info,
    required this.infoContainer,
    required this.textPrimary,
    required this.textSecondary,
    required this.border,
    required this.controlBorder,
  });

  static const ObatSakuTokens light = ObatSakuTokens(
    background: Color(0xFFF0FDFA),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFE6F4F7),
    primary: Color(0xFF0E7490),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFCFFAFE),
    onPrimaryContainer: Color(0xFF164E63),
    accent: Color(0xFF047857),
    onAccent: Color(0xFFFFFFFF),
    accentContainer: Color(0xFFD1FAE5),
    onAccentContainer: Color(0xFF065F46),
    warning: Color(0xFF92400E),
    warningContainer: Color(0xFFFEF3C7),
    danger: Color(0xFFB91C1C),
    onDanger: Color(0xFFFFFFFF),
    dangerContainer: Color(0xFFFEE2E2),
    info: Color(0xFF1D4ED8),
    infoContainer: Color(0xFFDBEAFE),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF334155),
    border: Color(0xFFCBD5E1),
    controlBorder: Color(0xFF64748B),
  );

  static const ObatSakuTokens dark = ObatSakuTokens(
    background: Color(0xFF0B131A),
    surface: Color(0xFF121E28),
    surfaceAlt: Color(0xFF182834),
    primary: Color(0xFF22D3EE),
    onPrimary: Color(0xFF082F49),
    primaryContainer: Color(0xFF164E63),
    onPrimaryContainer: Color(0xFFCFFAFE),
    accent: Color(0xFF34D399),
    onAccent: Color(0xFF022C22),
    accentContainer: Color(0xFF064E3B),
    onAccentContainer: Color(0xFFA7F3D0),
    warning: Color(0xFFFCD34D),
    warningContainer: Color(0xFF451A03),
    danger: Color(0xFFFCA5A5),
    onDanger: Color(0xFF450A0A),
    dangerContainer: Color(0xFF450A0A),
    info: Color(0xFF93C5FD),
    infoContainer: Color(0xFF1E3A8A),
    textPrimary: Color(0xFFF1F5F9),
    textSecondary: Color(0xFFCBD5E1),
    border: Color(0xFF334155),
    controlBorder: Color(0xFF94A3B8),
  );

  @override
  ObatSakuTokens copyWith({
    Color? background,
    Color? surface,
    Color? surfaceAlt,
    Color? primary,
    Color? onPrimary,
    Color? primaryContainer,
    Color? onPrimaryContainer,
    Color? accent,
    Color? onAccent,
    Color? accentContainer,
    Color? onAccentContainer,
    Color? warning,
    Color? warningContainer,
    Color? danger,
    Color? onDanger,
    Color? dangerContainer,
    Color? info,
    Color? infoContainer,
    Color? textPrimary,
    Color? textSecondary,
    Color? border,
    Color? controlBorder,
  }) {
    return ObatSakuTokens(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      primary: primary ?? this.primary,
      onPrimary: onPrimary ?? this.onPrimary,
      primaryContainer: primaryContainer ?? this.primaryContainer,
      onPrimaryContainer: onPrimaryContainer ?? this.onPrimaryContainer,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      accentContainer: accentContainer ?? this.accentContainer,
      onAccentContainer: onAccentContainer ?? this.onAccentContainer,
      warning: warning ?? this.warning,
      warningContainer: warningContainer ?? this.warningContainer,
      danger: danger ?? this.danger,
      onDanger: onDanger ?? this.onDanger,
      dangerContainer: dangerContainer ?? this.dangerContainer,
      info: info ?? this.info,
      infoContainer: infoContainer ?? this.infoContainer,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      border: border ?? this.border,
      controlBorder: controlBorder ?? this.controlBorder,
    );
  }

  @override
  ObatSakuTokens lerp(ThemeExtension<ObatSakuTokens>? other, double t) {
    if (other is! ObatSakuTokens) return this;
    return ObatSakuTokens(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      primaryContainer: Color.lerp(primaryContainer, other.primaryContainer, t)!,
      onPrimaryContainer:
          Color.lerp(onPrimaryContainer, other.onPrimaryContainer, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      accentContainer: Color.lerp(accentContainer, other.accentContainer, t)!,
      onAccentContainer:
          Color.lerp(onAccentContainer, other.onAccentContainer, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningContainer: Color.lerp(warningContainer, other.warningContainer, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      onDanger: Color.lerp(onDanger, other.onDanger, t)!,
      dangerContainer: Color.lerp(dangerContainer, other.dangerContainer, t)!,
      info: Color.lerp(info, other.info, t)!,
      infoContainer: Color.lerp(infoContainer, other.infoContainer, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      border: Color.lerp(border, other.border, t)!,
      controlBorder: Color.lerp(controlBorder, other.controlBorder, t)!,
    );
  }
}

extension ObatSakuThemeContext on BuildContext {
  ObatSakuTokens get tokens =>
      Theme.of(this).extension<ObatSakuTokens>() ?? ObatSakuTokens.light;
}

class AppTheme {
  static ThemeData light() => _buildTheme(Brightness.light, ObatSakuTokens.light);
  static ThemeData dark() => _buildTheme(Brightness.dark, ObatSakuTokens.dark);

  static ThemeData _buildTheme(Brightness brightness, ObatSakuTokens t) {
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: t.primary,
      onPrimary: t.onPrimary,
      primaryContainer: t.primaryContainer,
      onPrimaryContainer: t.onPrimaryContainer,
      secondary: t.accent,
      onSecondary: t.onAccent,
      secondaryContainer: t.primaryContainer,
      onSecondaryContainer: t.onPrimaryContainer,
      error: t.danger,
      onError: t.onDanger,
      surface: t.surface,
      onSurface: t.textPrimary,
      onSurfaceVariant: t.textSecondary,
      outline: t.controlBorder,
      outlineVariant: t.border,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: t.background,
      extensions: [t],
      appBarTheme: AppBarTheme(
        backgroundColor: brightness == Brightness.light ? t.primary : t.surface,
        foregroundColor:
            brightness == Brightness.light ? t.onPrimary : t.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: t.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: t.border, width: 1),
        ),
      ),
      dividerTheme: DividerThemeData(color: t.border, thickness: 1),
      chipTheme: ChipThemeData(
        backgroundColor: t.surface,
        selectedColor: t.primaryContainer,
        labelStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: t.textPrimary,
        ),
        secondaryLabelStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: t.onPrimaryContainer,
        ),
        side: WidgetStateBorderSide.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return BorderSide(
            color: selected ? t.primary : t.controlBorder,
            width: 1.2,
          );
        }),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: t.surface,
        labelStyle: TextStyle(color: t.textSecondary, fontSize: 14),
        hintStyle: TextStyle(color: t.textSecondary, fontSize: 14),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: t.controlBorder, width: 1.2),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: t.controlBorder, width: 1.2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: t.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: t.danger, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          side: BorderSide(color: t.controlBorder, width: 1.2),
          foregroundColor: t.primary,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: t.primary,
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: t.surface,
        indicatorColor: brightness == Brightness.light
            ? const Color(0xFF99F6E4)
            : const Color(0xFF155E75),
        surfaceTintColor: Colors.transparent,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected
                ? (brightness == Brightness.light
                    ? t.textPrimary
                    : const Color(0xFFECFEFF))
                : t.textSecondary,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? (brightness == Brightness.light
                    ? t.textPrimary
                    : const Color(0xFFECFEFF))
                : t.textSecondary,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: t.surface,
        indicatorColor: brightness == Brightness.light
            ? const Color(0xFF99F6E4)
            : const Color(0xFF155E75),
        selectedIconTheme: IconThemeData(
          color: brightness == Brightness.light
              ? t.textPrimary
              : const Color(0xFFECFEFF),
        ),
        unselectedIconTheme: IconThemeData(color: t.textSecondary),
        selectedLabelTextStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: brightness == Brightness.light
              ? t.textPrimary
              : const Color(0xFFECFEFF),
        ),
        unselectedLabelTextStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: t.textSecondary,
        ),
      ),
    );
  }
}

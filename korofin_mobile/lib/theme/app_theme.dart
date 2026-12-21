import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_spacing.dart';
import 'app_text_styles.dart';

/// ThemeData claro y oscuro de KoroFin, según el sistema de diseño "Premium
/// Fintech OS" (Stitch): superficies planas y oscuras con capas de "vidrio"
/// (blanco al 4-8 % y borde de 1 px), acento monocromático plata, formas
/// ultra redondeadas y tipografía Geist + Hanken Grotesk.
class AppTheme {
  AppTheme._();

  static ThemeData light() => _build(brightness: Brightness.light);

  static ThemeData dark() => _build(brightness: Brightness.dark);

  static KoroFinColors _tokens(Brightness brightness) {
    final bool dark = brightness == Brightness.dark;
    return KoroFinColors(
      background: dark ? AppColors.darkBackground : AppColors.lightBackground,
      surface: dark ? AppColors.darkSurface : AppColors.lightSurface,
      surfaceElevated:
          dark ? AppColors.darkSurfaceElevated : AppColors.lightSurfaceElevated,
      surfaceHighest:
          dark ? AppColors.darkSurfaceHighest : AppColors.lightBorderStrong,
      foreground: dark ? AppColors.darkForeground : AppColors.lightForeground,
      mutedForeground:
          dark ? AppColors.darkMutedForeground : AppColors.lightMutedForeground,
      border: dark ? AppColors.darkBorder : AppColors.lightBorder,
      borderStrong:
          dark ? AppColors.darkBorderStrong : AppColors.lightBorderStrong,
      accent: dark ? AppColors.darkAccent : AppColors.lightAccent,
      onAccent: dark ? AppColors.darkOnAccent : AppColors.lightOnAccent,
      secondary: dark ? AppColors.darkSecondary : AppColors.lightSecondary,
      tertiary: dark ? AppColors.darkTertiary : AppColors.lightTertiary,
      success: dark ? AppColors.darkSuccess : AppColors.lightSuccess,
      danger: dark ? AppColors.darkDanger : AppColors.lightDanger,
      warning: dark ? AppColors.darkWarning : AppColors.lightWarning,
      info: dark ? AppColors.darkInfo : AppColors.lightInfo,
      // "Vidrio": relleno blanco al 4 % (oscuro) y borde que va de blanco 15 %
      // a 5 % de arriba hacia abajo, como una luz de borde.
      glassFill: dark ? const Color(0x0AFFFFFF) : const Color(0xB3FFFFFF),
      glassFillStrong: dark ? const Color(0x14FFFFFF) : const Color(0xE6FFFFFF),
      glassBorderTop: dark ? const Color(0x26FFFFFF) : const Color(0x14000000),
      glassBorderBottom: dark ? const Color(0x0DFFFFFF) : const Color(0x0A000000),
    );
  }

  static ThemeData _build({required Brightness brightness}) {
    final KoroFinColors k = _tokens(brightness);
    final bool isDark = brightness == Brightness.dark;

    final ColorScheme colorScheme = ColorScheme(
      brightness: brightness,
      primary: k.accent,
      onPrimary: k.onAccent,
      secondary: k.secondary,
      onSecondary: isDark ? AppColors.darkOnAccent : AppColors.lightOnAccent,
      tertiary: k.tertiary,
      onTertiary: AppColors.darkOnAccent,
      error: k.danger,
      onError: isDark ? const Color(0xFF690005) : Colors.white,
      surface: k.surface,
      onSurface: k.foreground,
      onSurfaceVariant: k.mutedForeground,
      surfaceContainerLowest: k.background,
      surfaceContainerLow: k.surface,
      surfaceContainer: k.surfaceElevated,
      surfaceContainerHigh: k.surfaceElevated,
      surfaceContainerHighest: k.surfaceHighest,
      outline: k.borderStrong,
      outlineVariant: k.border,
    );

    final RoundedRectangleBorder pill =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.pill));

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: k.background,
      canvasColor: k.background,
      splashFactory: InkRipple.splashFactory,
      dividerColor: k.border,
      fontFamily: AppTextStyles.bodyFamily,
      textTheme: TextTheme(
        displayLarge: AppTextStyles.displayLarge(k.foreground),
        headlineLarge: AppTextStyles.headlineLarge(k.foreground),
        headlineMedium: AppTextStyles.headlineMedium(k.foreground),
        titleLarge: AppTextStyles.titleLarge(k.foreground),
        titleMedium: AppTextStyles.titleMedium(k.foreground),
        bodyLarge: AppTextStyles.bodyLarge(k.foreground),
        bodyMedium: AppTextStyles.bodyMedium(k.mutedForeground),
        labelMedium: AppTextStyles.labelMedium(k.foreground),
        labelSmall: AppTextStyles.labelSmall(k.mutedForeground),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: k.background,
        foregroundColor: k.foreground,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: AppTextStyles.headlineMedium(k.foreground),
        iconTheme: IconThemeData(color: k.foreground, size: 22),
      ),
      cardTheme: CardThemeData(
        color: k.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          side: BorderSide(color: k.border),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: k.surfaceElevated,
        selectedColor: k.accent,
        labelStyle: AppTextStyles.labelSmall(k.foreground),
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md, vertical: AppSpacing.xs),
        shape: pill,
        side: BorderSide(color: k.border),
      ),
      // Botón primario: píldora sólida del color de acento (blanco "Ghost
      // White" en oscuro, obsidiana en claro).
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: k.accent,
          foregroundColor: k.onAccent,
          disabledBackgroundColor: k.accent.withValues(alpha: 0.35),
          disabledForegroundColor: k.onAccent.withValues(alpha: 0.6),
          minimumSize: const Size.fromHeight(52),
          shape: pill,
          textStyle: AppTextStyles.titleMedium(k.onAccent),
          elevation: 0,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: k.accent,
          foregroundColor: k.onAccent,
          disabledBackgroundColor: k.accent.withValues(alpha: 0.35),
          minimumSize: const Size.fromHeight(52),
          shape: pill,
          textStyle: AppTextStyles.titleMedium(k.onAccent),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: k.foreground,
          minimumSize: const Size.fromHeight(52),
          side: BorderSide(color: k.borderStrong),
          shape: pill,
          textStyle: AppTextStyles.titleMedium(k.foreground),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: k.foreground,
          shape: pill,
          textStyle: AppTextStyles.labelMedium(k.foreground),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: k.foreground),
      ),
      // Inputs "de precisión": sin relleno, solo una línea inferior de 2 px en
      // plata que al enfocar pasa a un contorno de píldora completo.
      inputDecorationTheme: InputDecorationTheme(
        filled: false,
        contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg, vertical: AppSpacing.md),
        hintStyle: AppTextStyles.bodyLarge(k.mutedForeground),
        labelStyle: AppTextStyles.bodyMedium(k.mutedForeground),
        floatingLabelStyle: AppTextStyles.labelSmall(k.secondary),
        helperStyle: AppTextStyles.caption(k.mutedForeground),
        errorStyle: AppTextStyles.caption(k.danger),
        border: UnderlineInputBorder(
          borderSide: BorderSide(color: k.secondary.withValues(alpha: 0.7), width: 2),
        ),
        enabledBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: k.secondary.withValues(alpha: 0.7), width: 2),
        ),
        disabledBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: k.border, width: 2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.pill),
          borderSide: BorderSide(color: k.accent, width: 1.5),
        ),
        errorBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: k.danger, width: 2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.pill),
          borderSide: BorderSide(color: k.danger, width: 1.5),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? k.onAccent
              : k.mutedForeground,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? k.accent
              : k.surfaceElevated,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.transparent
              : k.borderStrong,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: k.accent,
        linearTrackColor: k.foreground.withValues(alpha: 0.1),
        circularTrackColor: k.foreground.withValues(alpha: 0.1),
      ),
      // Barra inferior: se pinta en `ScaffoldWithNav` (vidrio con desenfoque);
      // acá solo quedan los colores base de los ítems.
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.transparent,
        elevation: 0,
        indicatorColor: k.foreground.withValues(alpha: 0.1),
        indicatorShape: pill,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected)
                ? k.foreground
                : k.mutedForeground,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => AppTextStyles.caption(
            states.contains(WidgetState.selected)
                ? k.foreground
                : k.mutedForeground,
          ),
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: k.surface,
        selectedItemColor: k.foreground,
        unselectedItemColor: k.mutedForeground,
        showUnselectedLabels: true,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: k.foreground,
        unselectedLabelColor: k.mutedForeground,
        labelStyle: AppTextStyles.labelMedium(k.foreground),
        unselectedLabelStyle: AppTextStyles.labelMedium(k.mutedForeground),
        indicatorColor: k.accent,
        dividerColor: k.border,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: k.accent,
        foregroundColor: k.onAccent,
        elevation: 0,
        shape: const CircleBorder(),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: k.surfaceElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.xl),
          side: BorderSide(color: k.border),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: k.surface,
        showDragHandle: true,
        dragHandleColor: k.borderStrong,
        shape: RoundedRectangleBorder(
          borderRadius:
              const BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
          side: BorderSide(color: k.border),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: k.surfaceElevated,
        contentTextStyle: AppTextStyles.bodyMedium(k.foreground),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          side: BorderSide(color: k.border),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: Colors.transparent,
          foregroundColor: k.mutedForeground,
          selectedBackgroundColor: k.accent,
          selectedForegroundColor: k.onAccent,
          side: BorderSide(color: k.borderStrong),
          textStyle: AppTextStyles.labelMedium(k.foreground),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: k.mutedForeground,
        textColor: k.foreground,
        titleTextStyle: AppTextStyles.bodyLarge(k.foreground),
        subtitleTextStyle: AppTextStyles.bodyMedium(k.mutedForeground),
      ),
      dividerTheme: DividerThemeData(color: k.border, thickness: 1, space: 1),
      iconTheme: IconThemeData(color: k.foreground, size: 22),
      extensions: <ThemeExtension<dynamic>>[k],
    );
  }
}

/// Tokens semánticos de KoroFin. Los widgets leen
/// `context.koroColors` en vez de ramificar por `Theme.brightness`.
class KoroFinColors extends ThemeExtension<KoroFinColors> {
  const KoroFinColors({
    required this.background,
    required this.surface,
    required this.surfaceElevated,
    required this.surfaceHighest,
    required this.foreground,
    required this.mutedForeground,
    required this.border,
    required this.borderStrong,
    required this.accent,
    required this.onAccent,
    required this.secondary,
    required this.tertiary,
    required this.success,
    required this.danger,
    required this.warning,
    required this.info,
    required this.glassFill,
    required this.glassFillStrong,
    required this.glassBorderTop,
    required this.glassBorderBottom,
  });

  final Color background;
  final Color surface;
  final Color surfaceElevated;
  final Color surfaceHighest;
  final Color foreground;
  final Color mutedForeground;
  final Color border;
  final Color borderStrong;

  /// Color de acción principal: "Ghost White" en oscuro, obsidiana en claro.
  /// El texto o ícono encima va en [onAccent].
  final Color accent;
  final Color onAccent;
  final Color secondary;
  final Color tertiary;

  /// Semánticos: ingreso / crecimiento, gasto / error, alerta, información.
  final Color success;
  final Color danger;
  final Color warning;
  final Color info;

  /// Capas de vidrio (tarjetas nivel 1 y paneles nivel 2).
  final Color glassFill;
  final Color glassFillStrong;
  final Color glassBorderTop;
  final Color glassBorderBottom;

  @override
  KoroFinColors copyWith({
    Color? background,
    Color? surface,
    Color? surfaceElevated,
    Color? surfaceHighest,
    Color? foreground,
    Color? mutedForeground,
    Color? border,
    Color? borderStrong,
    Color? accent,
    Color? onAccent,
    Color? secondary,
    Color? tertiary,
    Color? success,
    Color? danger,
    Color? warning,
    Color? info,
    Color? glassFill,
    Color? glassFillStrong,
    Color? glassBorderTop,
    Color? glassBorderBottom,
  }) {
    return KoroFinColors(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      surfaceHighest: surfaceHighest ?? this.surfaceHighest,
      foreground: foreground ?? this.foreground,
      mutedForeground: mutedForeground ?? this.mutedForeground,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      secondary: secondary ?? this.secondary,
      tertiary: tertiary ?? this.tertiary,
      success: success ?? this.success,
      danger: danger ?? this.danger,
      warning: warning ?? this.warning,
      info: info ?? this.info,
      glassFill: glassFill ?? this.glassFill,
      glassFillStrong: glassFillStrong ?? this.glassFillStrong,
      glassBorderTop: glassBorderTop ?? this.glassBorderTop,
      glassBorderBottom: glassBorderBottom ?? this.glassBorderBottom,
    );
  }

  @override
  KoroFinColors lerp(ThemeExtension<KoroFinColors>? other, double t) {
    if (other is! KoroFinColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return KoroFinColors(
      background: l(background, other.background),
      surface: l(surface, other.surface),
      surfaceElevated: l(surfaceElevated, other.surfaceElevated),
      surfaceHighest: l(surfaceHighest, other.surfaceHighest),
      foreground: l(foreground, other.foreground),
      mutedForeground: l(mutedForeground, other.mutedForeground),
      border: l(border, other.border),
      borderStrong: l(borderStrong, other.borderStrong),
      accent: l(accent, other.accent),
      onAccent: l(onAccent, other.onAccent),
      secondary: l(secondary, other.secondary),
      tertiary: l(tertiary, other.tertiary),
      success: l(success, other.success),
      danger: l(danger, other.danger),
      warning: l(warning, other.warning),
      info: l(info, other.info),
      glassFill: l(glassFill, other.glassFill),
      glassFillStrong: l(glassFillStrong, other.glassFillStrong),
      glassBorderTop: l(glassBorderTop, other.glassBorderTop),
      glassBorderBottom: l(glassBorderBottom, other.glassBorderBottom),
    );
  }
}

extension KoroFinColorsX on BuildContext {
  KoroFinColors get koroColors => Theme.of(this).extension<KoroFinColors>()!;
}

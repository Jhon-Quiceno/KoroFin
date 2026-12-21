import 'package:flutter/material.dart';

/// Tokens de color del rediseño "Premium Fintech OS" (Stitch, proyecto
/// "Smart Finance Platform"): fundación monocromática plata y obsidiana, con
/// color semántico solo donde hay significado (ingreso, gasto, alerta).
///
/// El modo oscuro sigue el diseño tal cual (fondo `#0A0A0A`, contenedores
/// `#121212`, acento "Ghost White" `#F8FAFC`). El modo claro es su inversión:
/// fondo plata, tarjetas blancas y obsidiana como acento.
class AppColors {
  AppColors._();

  // Verde de marca: la cuña del símbolo de KoroFin. `brandMint` sobre fondos
  // oscuros; `brandEmerald` sobre fondos claros (contraste).
  static const Color brandMint = Color(0xFF6EE7B7); // emerald-300
  static const Color brandEmerald = Color(0xFF059669); // emerald-600

  // ---- Modo oscuro (Stitch) ----
  static const Color darkBackground = Color(0xFF0A0A0A); // Nivel 0
  static const Color darkSurface = Color(0xFF121212); // contenedores
  static const Color darkSurfaceElevated = Color(0xFF201F1F); // surface-container
  static const Color darkSurfaceHighest = Color(0xFF353535);
  static const Color darkForeground = Color(0xFFE5E2E1); // on-surface
  static const Color darkMutedForeground = Color(0xFF94A3B8); // secundario
  static const Color darkBorder = Color(0xFF2B2B2B); // ~ blanco al 10 %
  static const Color darkBorderStrong = Color(0xFF444749); // outline-variant
  static const Color darkAccent = Color(0xFFF8FAFC); // "Ghost White"
  static const Color darkOnAccent = Color(0xFF0A0A0A);
  static const Color darkSecondary = Color(0xFF94A3B8); // plata azulada
  static const Color darkTertiary = Color(0xFFFFF9F0); // crema

  // Semánticos sobre oscuro: saturados pero legibles.
  static const Color darkSuccess = Color(0xFF34D399); // esmeralda
  static const Color darkDanger = Color(0xFFF87171); // rojo vibrante
  static const Color darkWarning = Color(0xFFFBBF24); // ámbar
  static const Color darkInfo = Color(0xFF93C5FD);

  // ---- Modo claro (inversión plata y obsidiana) ----
  static const Color lightBackground = Color(0xFFF4F5F7);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceElevated = Color(0xFFEBEDF0);
  static const Color lightForeground = Color(0xFF0F172A);
  static const Color lightMutedForeground = Color(0xFF64748B);
  static const Color lightBorder = Color(0xFFE2E5EA);
  static const Color lightBorderStrong = Color(0xFFCBD1D9);
  static const Color lightAccent = Color(0xFF0F172A); // obsidiana
  static const Color lightOnAccent = Color(0xFFFFFFFF);
  static const Color lightSecondary = Color(0xFF475569);
  static const Color lightTertiary = Color(0xFFFFF9F0);

  static const Color lightSuccess = Color(0xFF059669);
  static const Color lightDanger = Color(0xFFDC2626);
  static const Color lightWarning = Color(0xFFD97706);
  static const Color lightInfo = Color(0xFF2563EB);

  /// Paleta de categorías (chips, íconos, gráficas). Colores vivos que se leen
  /// bien tanto sobre `#0A0A0A` como sobre plata.
  static const List<Color> categoryPalette = <Color>[
    Color(0xFFEF4444), // rojo
    Color(0xFFF59E0B), // ámbar
    Color(0xFF10B981), // esmeralda
    Color(0xFF3B82F6), // azul
    Color(0xFF8B5CF6), // violeta
    Color(0xFF14B8A6), // teal
    Color(0xFFEC4899), // rosa
    Color(0xFF94A3B8), // plata
  ];
}

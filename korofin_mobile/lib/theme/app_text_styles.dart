
import 'package:flutter/material.dart';

/// Escala tipográfica del rediseño "Premium Fintech OS".
///
/// - Titulares, etiquetas y cifras: **Geist**, con tracking negativo para que
///   los titulares se lean como una sola unidad sólida.
/// - Cuerpo y descripciones: **Hanken Grotesk**.
/// - Cifras financieras: Geist con números tabulares, para que las columnas de
///   montos queden alineadas.
///
/// Ambas fuentes van empaquetadas como assets (variables, eje `wght`), así que
/// no dependen de internet. El peso se fija con `fontWeight` *y* con la
/// variación `wght`, para que se respete igual en todas las plataformas.
class AppTextStyles {
  AppTextStyles._();

  static const String _geist = 'Geist';
  static const String _hanken = 'HankenGrotesk';

  static TextStyle _style(
    String family,
    double size,
    int weight, {
    double? height,
    double? tracking,
    bool tabular = false,
  }) {
    return TextStyle(
      fontFamily: family,
      fontSize: size,
      fontWeight: FontWeight.values[(weight ~/ 100) - 1],
      fontVariations: <FontVariation>[FontVariation('wght', weight.toDouble())],
      height: height,
      // El diseño expresa el tracking en em; en Flutter es en píxeles lógicos.
      letterSpacing: tracking == null ? null : tracking * size,
      fontFeatures:
          tabular ? const <FontFeature>[FontFeature.tabularFigures()] : null,
    );
  }

  /// Familia por defecto del tema (cuerpo).
  static const String bodyFamily = _hanken;

  static TextStyle displayLarge(Color color) =>
      _style(_geist, 36, 700, height: 1.1, tracking: -0.04).copyWith(color: color);

  static TextStyle headlineLarge(Color color) =>
      _style(_geist, 32, 600, height: 1.2, tracking: -0.03).copyWith(color: color);

  static TextStyle headlineMedium(Color color) =>
      _style(_geist, 24, 600, height: 1.3, tracking: -0.02).copyWith(color: color);

  static TextStyle titleLarge(Color color) =>
      _style(_geist, 20, 600, height: 1.3, tracking: -0.01).copyWith(color: color);

  static TextStyle titleMedium(Color color) =>
      _style(_geist, 16, 600, height: 1.3, tracking: -0.005).copyWith(color: color);

  static TextStyle bodyLarge(Color color) =>
      _style(_hanken, 16, 400, height: 1.5).copyWith(color: color);

  static TextStyle bodyMedium(Color color) =>
      _style(_hanken, 14, 400, height: 1.5).copyWith(color: color);

  static TextStyle bodyMediumMedium(Color color) =>
      _style(_hanken, 14, 500, height: 1.5).copyWith(color: color);

  /// Etiqueta de 14 px (botones, chips grandes, encabezados de lista).
  static TextStyle labelMedium(Color color) =>
      _style(_geist, 14, 500, height: 1.2, tracking: 0.02).copyWith(color: color);

  static TextStyle labelSmall(Color color) =>
      _style(_geist, 12, 500, height: 1.3, tracking: 0.02).copyWith(color: color);

  static TextStyle caption(Color color) =>
      _style(_geist, 11, 500, height: 1.3, tracking: 0.03).copyWith(color: color);

  /// Cifra protagonista (saldo, total del mes).
  static TextStyle numericLarge(Color color) => _style(_geist, 36, 700,
          height: 1.05, tracking: -0.04, tabular: true)
      .copyWith(color: color);

  /// Cifra de lista o tarjeta (montos, porcentajes).
  static TextStyle numericData(Color color) => _style(_geist, 20, 600,
          height: 1.1, tracking: -0.01, tabular: true)
      .copyWith(color: color);

  /// Cifra pequeña dentro de una fila (monto de una transacción).
  static TextStyle numericSmall(Color color) => _style(_geist, 15, 600,
          height: 1.2, tracking: -0.005, tabular: true)
      .copyWith(color: color);
}

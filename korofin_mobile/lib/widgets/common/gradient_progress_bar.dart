import 'package:flutter/material.dart';

import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';

/// Barra de progreso del sistema de diseño: pista `foreground` al 10 % y
/// relleno con degradado de dos paradas del color semántico, extremos
/// redondeados.
class GradientProgressBar extends StatelessWidget {
  const GradientProgressBar({
    super.key,
    required this.value,
    required this.color,
    this.height = 8,
  });

  /// Entre 0 y 1; se acota por seguridad.
  final double value;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    final double ratio = value.isNaN ? 0 : value.clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.pill),
      child: Container(
        height: height,
        color: koro.foreground.withValues(alpha: 0.1),
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: ratio,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.pill),
              gradient: LinearGradient(
                colors: <Color>[color, color.withValues(alpha: 0.65)],
              ),
            ),
            child: SizedBox(height: height),
          ),
        ),
      ),
    );
  }
}

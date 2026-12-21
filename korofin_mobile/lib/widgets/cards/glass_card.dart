import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';

/// Tarjeta de "vidrio" del sistema de diseño: relleno translúcido y un borde
/// de 1 px con degradado de arriba hacia abajo (luz de borde). Es el contenedor
/// por defecto de cualquier bloque de contenido.
///
/// [blur] solo tiene sentido cuando hay contenido detrás (barras flotantes,
/// paneles, avisos). Sobre un fondo plano no se nota y encarece el render, así
/// que por defecto está apagado.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.radius = AppRadii.lg,
    this.strong = false,
    this.blur = false,
    this.accentColor,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  /// Panel de nivel 2 (relleno al 8 %): modales y elementos que flotan.
  final bool strong;
  final bool blur;

  /// Si se indica, agrega una barra de acento de 4 px en el borde izquierdo
  /// (deuda pendiente, proyección, aviso).
  final Color? accentColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final KoroFinColors k = context.koroColors;
    final BorderRadius borderRadius = BorderRadius.circular(radius);

    Widget content = Padding(padding: padding, child: child);
    if (accentColor != null) {
      content = Stack(
        children: <Widget>[
          content,
          Positioned(
            left: 0,
            top: radius * 0.6,
            bottom: radius * 0.6,
            child: Container(
              width: 4,
              decoration: BoxDecoration(
                color: accentColor,
                borderRadius: const BorderRadius.horizontal(
                  right: Radius.circular(AppRadii.pill),
                ),
              ),
            ),
          ),
        ],
      );
    }

    Widget card = CustomPaint(
      foregroundPainter: _RimLightPainter(
        top: k.glassBorderTop,
        bottom: k.glassBorderBottom,
        radius: radius,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: strong ? k.glassFillStrong : k.glassFill,
          borderRadius: borderRadius,
        ),
        child: onTap == null
            ? content
            : Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: borderRadius,
                  onTap: onTap,
                  child: content,
                ),
              ),
      ),
    );

    card = ClipRRect(borderRadius: borderRadius, child: card);

    if (blur) {
      card = ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: card,
        ),
      );
    }
    return card;
  }
}

/// Borde de 1 px con degradado vertical, dibujado por encima del relleno.
class _RimLightPainter extends CustomPainter {
  const _RimLightPainter({
    required this.top,
    required this.bottom,
    required this.radius,
  });

  final Color top;
  final Color bottom;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect rect = Offset.zero & size;
    final RRect rrect = RRect.fromRectAndRadius(
      rect.deflate(0.5),
      Radius.circular(radius),
    );
    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[top, bottom],
      ).createShader(rect);
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(_RimLightPainter old) =>
      old.top != top || old.bottom != bottom || old.radius != radius;
}

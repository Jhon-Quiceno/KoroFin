import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';

/// Símbolo de KoroFin: una K de trazo grueso y puntas redondas cuya "moneda"
/// (el valor que crece) flota arriba a la derecha. La K va en [color] y la
/// moneda en [accentColor].
///
/// Se dibuja con un [CustomPainter] a partir de la misma geometría del SVG
/// maestro (`design/identidad/korofin-symbol.svg`, lienzo de 256), así que
/// escala nítido a cualquier tamaño sin depender de un paquete de SVG.
class KoroMark extends StatelessWidget {
  const KoroMark({
    super.key,
    this.size = 44,
    this.color,
    this.accentColor,
    this.semanticLabel = 'KoroFin',
  });

  final double size;

  /// Por defecto, el color de texto principal del tema.
  final Color? color;

  /// Por defecto, el verde de marca que corresponde al brillo del tema.
  final Color? accentColor;

  /// `null` para un uso decorativo (no se anuncia a lectores de pantalla).
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Widget mark = CustomPaint(
      size: Size.square(size),
      painter: _KoroMarkPainter(
        color: color ?? theme.colorScheme.onSurface,
        accentColor:
            accentColor ??
            (isDark ? AppColors.brandMint : AppColors.brandEmerald),
      ),
    );
    if (semanticLabel == null) return ExcludeSemantics(child: mark);
    return Semantics(label: semanticLabel, image: true, child: mark);
  }
}

class _KoroMarkPainter extends CustomPainter {
  const _KoroMarkPainter({required this.color, required this.accentColor});

  final Color color;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 256, size.height / 256);

    // Tallo y brazos de la K: un solo trazo con puntas y uniones redondas.
    final Path k = Path()
      ..moveTo(67, 57)
      ..lineTo(67, 217)
      ..moveTo(143, 89)
      ..lineTo(95, 137)
      ..lineTo(171, 213);
    canvas.drawPath(
      k,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 36
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    canvas.drawCircle(const Offset(181, 51), 26, Paint()..color = accentColor);
  }

  @override
  bool shouldRepaint(_KoroMarkPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.accentColor != accentColor;
}

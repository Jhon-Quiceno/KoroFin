import 'package:flutter/material.dart';

import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';

/// Barra de progreso del sistema de diseño: pista `foreground` al 10 %, relleno
/// con degradado de dos paradas del color semántico y extremos redondeados.
class HubProgressBar extends StatelessWidget {
  const HubProgressBar({
    super.key,
    required this.value,
    required this.color,
    this.height = 8,
  });

  final double value;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final KoroFinColors k = context.koroColors;
    final double v = value.clamp(0.0, 1.0).toDouble();
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.pill),
      child: SizedBox(
        height: height,
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: ColoredBox(color: k.foreground.withValues(alpha: 0.1)),
            ),
            FractionallySizedBox(
              widthFactor: v,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: <Color>[color, color.withValues(alpha: 0.6)],
                  ),
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Encabezado de sección: título a la izquierda y, opcionalmente, una acción
/// de texto ("+ Nueva") o un widget cualquiera a la derecha.
class HubSectionHeader extends StatelessWidget {
  const HubSectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
    this.trailing,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final KoroFinColors k = context.koroColors;
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(title, style: AppTextStyles.titleLarge(k.foreground)),
        ),
        ?trailing,
        if (actionLabel != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              foregroundColor: k.foreground,
              minimumSize: const Size(48, 48),
              shape: const StadiumBorder(),
            ),
            child: Text(actionLabel!,
                style: AppTextStyles.labelMedium(k.foreground)),
          ),
      ],
    );
  }
}

/// Etiqueta de sección en mayúsculas pequeñas ("PENDIENTE", "TOTAL MENSUAL").
class HubCaption extends StatelessWidget {
  const HubCaption(this.text, {super.key, this.color, this.align});

  final String text;
  final Color? color;
  final TextAlign? align;

  @override
  Widget build(BuildContext context) => Text(
        text.toUpperCase(),
        textAlign: align,
        style: AppTextStyles.caption(color ?? context.koroColors.mutedForeground)
            .copyWith(letterSpacing: 1),
      );
}

/// Fila "etiqueta ... valor" para los resúmenes de las pantallas de detalle.
class HubInfoRow extends StatelessWidget {
  const HubInfoRow({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final KoroFinColors k = context.koroColors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Text(label, style: AppTextStyles.bodyMedium(k.mutedForeground)),
          Text(value, style: AppTextStyles.numericSmall(k.foreground)),
        ],
      ),
    );
  }
}

/// Contenedor de las hojas modales: vidrio de nivel 2 sobre la superficie, con
/// esquinas superiores grandes. Se usa dentro de `showModalBottomSheet` junto
/// con [hubSheetShape] y `clipBehavior: Clip.antiAlias`.
class HubSheetSurface extends StatelessWidget {
  const HubSheetSurface({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final KoroFinColors k = context.koroColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: k.glassFillStrong,
        border: Border(top: BorderSide(color: k.glassBorderTop)),
      ),
      child: child,
    );
  }
}

/// Forma de las hojas modales (esquinas superiores `xl`).
const ShapeBorder hubSheetShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
);

/// Cantidad de días de calendario hasta [date] (negativa si ya pasó).
int hubDaysUntil(DateTime date) {
  final DateTime now = DateUtils.dateOnly(DateTime.now());
  return DateUtils.dateOnly(date).difference(now).inDays;
}

/// "Vence hoy", "Vence en 3 días", "Vencida hace 2 días".
String hubDueLabel(DateTime date) {
  final int d = hubDaysUntil(date);
  if (d < 0) return 'Vencida hace ${-d} ${-d == 1 ? 'día' : 'días'}';
  if (d == 0) return 'Vence hoy';
  return 'Vence en $d ${d == 1 ? 'día' : 'días'}';
}

/// "Vence hoy", "En 3 días" (filas de suscripciones).
String hubNextPaymentLabel(DateTime date) {
  final int d = hubDaysUntil(date);
  if (d < 0) return 'Vencido hace ${-d} ${-d == 1 ? 'día' : 'días'}';
  if (d == 0) return 'Vence hoy';
  return 'En $d ${d == 1 ? 'día' : 'días'}';
}

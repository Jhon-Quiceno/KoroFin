import 'package:flutter/material.dart';

import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';
import '../../widgets/cards/glass_card.dart';

/// Aviso de error en tarjeta de vidrio con barra izquierda `danger`. Lo
/// comparten auth, ajustes, importar extracto y escanear recibo.
class ErrorNotice extends StatelessWidget {
  const ErrorNotice(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    return GlassCard(
      accentColor: koro.danger,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.md,
      ),
      radius: AppRadii.md,
      child: Row(
        children: [
          Icon(Icons.error_outline, size: 18, color: koro.danger),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: AppTextStyles.bodyMedium(koro.foreground),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import 'glass_card.dart';

/// Tarjeta de alerta accionable del Dashboard ("alertas de vencimientos",
/// "Deudas activas", insights de IA): vidrio con barra de acento izquierda del
/// color de [iconColor]. Cada una enlaza a otra pantalla o pestaña.
class LinkedAlertCard extends StatelessWidget {
  const LinkedAlertCard({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.description,
    required this.actionLabel,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String description;
  final String actionLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return GlassCard(
      accentColor: iconColor,
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleMedium),
                const SizedBox(height: AppSpacing.xs),
                Text(description, style: theme.textTheme.bodyMedium),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Text(actionLabel, style: AppTextStyles.labelMedium(iconColor)),
                    const SizedBox(width: AppSpacing.xs),
                    Icon(Icons.arrow_forward_rounded,
                        size: 14, color: iconColor),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

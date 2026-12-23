import 'package:flutter/material.dart';

import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';
import 'glass_card.dart';

/// Tarjeta KPI pequeña de Reportes (total ingresos/gastos/ahorro).
class KpiCard extends StatelessWidget {
  const KpiCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.trend,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final String? trend;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    return GlassCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(label.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption(koro.mutedForeground)
                  .copyWith(letterSpacing: 0.8)),
          const SizedBox(height: AppSpacing.xs),
          Text(value,
              style: AppTextStyles.numericData(koro.foreground),
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
          if (trend != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(trend!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.labelSmall(color)),
          ],
        ],
      ),
    );
  }
}

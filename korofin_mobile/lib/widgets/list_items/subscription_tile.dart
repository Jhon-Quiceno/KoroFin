import 'package:flutter/material.dart';

import '../../data/category_visuals.dart';
import '../../data/formatters.dart';
import '../../models/recurring_payment.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';
import '../cards/glass_card.dart';
import '../common/app_badge.dart';

/// Fila de un pago recurrente: próximo cobro, badge "vence pronto", switch de
/// activo/pausado y botón para registrar el pago del período.
class SubscriptionTile extends StatelessWidget {
  const SubscriptionTile({
    super.key,
    required this.payment,
    required this.onPay,
    required this.onToggle,
    this.onTap,
  });

  final RecurringPayment payment;
  final VoidCallback onPay;
  final VoidCallback onToggle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    final ThemeData theme = Theme.of(context);
    final Color color = CategoryVisuals.colorForName(payment.name);
    final bool dimmed = !payment.isActive;
    return Opacity(
      opacity: dimmed ? 0.55 : 1,
      child: GlassCard(
        onTap: onTap,
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(CategoryVisuals.iconForName(payment.name),
                  size: 20, color: color),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(payment.name, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    '${payment.frequency.label} · '
                    'próximo ${AppFormatters.shortDate(payment.nextPaymentDate)}',
                    style: theme.textTheme.bodyMedium,
                  ),
                  if (payment.isDueSoon) ...[
                    const SizedBox(height: AppSpacing.xs),
                    AppBadge(
                        label: 'Vence pronto',
                        color: koro.warning,
                        icon: Icons.schedule),
                  ],
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(AppFormatters.currency(payment.amount),
                    style: AppTextStyles.numericSmall(koro.foreground)),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (payment.isActive)
                      TextButton(
                        onPressed: onPay,
                        style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(48, 48)),
                        child: const Text('Pagar'),
                      ),
                    Switch.adaptive(
                      value: payment.isActive,
                      onChanged: (_) => onToggle(),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

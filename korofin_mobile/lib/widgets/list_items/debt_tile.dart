import 'package:flutter/material.dart';

import '../../data/formatters.dart';
import '../../models/debt.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';
import '../cards/glass_card.dart';
import '../common/gradient_progress_bar.dart';

/// Tarjeta de una deuda: barra de acento izquierda (rojo si vence en una
/// semana o ya venció, ámbar si no), barra de progreso pagado/pendiente,
/// tocable para abrir el detalle.
class DebtTile extends StatelessWidget {
  const DebtTile({super.key, required this.debt, required this.onTap});

  final Debt debt;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    final ThemeData theme = Theme.of(context);
    final DateTime? due = debt.dueDate;
    final bool urgent =
        due != null && due.difference(DateTime.now()).inDays <= 7;
    return GlassCard(
      accentColor: urgent ? koro.danger : koro.warning,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(debt.name, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      due != null
                          ? 'Vence ${AppFormatters.shortDate(due)}'
                          : (debt.interestRate != null
                              ? 'Interés ${debt.interestRate!.toStringAsFixed(1)}%'
                              : 'Sin fecha de vencimiento'),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(AppFormatters.currency(debt.remainingAmount),
                  style: AppTextStyles.numericSmall(koro.foreground)),
              Icon(Icons.chevron_right_rounded, color: koro.mutedForeground),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          GradientProgressBar(value: debt.progress, color: koro.success),
          const SizedBox(height: AppSpacing.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Pagado ${AppFormatters.currency(debt.paidAmount)}',
                  style: theme.textTheme.bodyMedium),
              Text('Resta ${AppFormatters.currency(debt.remainingAmount)}',
                  style: theme.textTheme.bodyMedium),
            ],
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../data/formatters.dart';
import '../../models/credit_card.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';
import '../cards/glass_card.dart';
import '../common/gradient_progress_bar.dart';

/// Tile de tarjeta de crédito en vidrio: nombre, franquicia, banco y barra de
/// uso del cupo (verde, ámbar o rojo según qué tan usado esté). Tocable para
/// abrir el detalle.
class CreditCardTile extends StatelessWidget {
  const CreditCardTile({super.key, required this.card, required this.onTap});

  final CreditCard card;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    final double ratio = card.usageRatio;
    final Color usageColor = ratio >= 0.85
        ? koro.danger
        : ratio >= 0.6
            ? koro.warning
            : koro.success;
    return GlassCard(
      strong: true,
      radius: AppRadii.xl,
      padding: const EdgeInsets.all(AppSpacing.xl),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.credit_card_outlined,
                  size: 20, color: koro.mutedForeground),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(card.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.titleMedium(koro.foreground)),
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Text(card.bank ?? card.franchise.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: AppTextStyles.labelSmall(koro.mutedForeground)),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(card.franchise.label.toUpperCase(),
              style: AppTextStyles.caption(koro.mutedForeground)
                  .copyWith(letterSpacing: 1.2)),
          const SizedBox(height: AppSpacing.lg),
          GradientProgressBar(value: ratio, color: usageColor, height: 6),
          const SizedBox(height: AppSpacing.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _Stat(label: 'Disponible', value: card.availableCredit),
              _Stat(label: 'Usado', value: card.currentBalance, end: true),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.end = false});

  final String label;
  final double value;
  final bool end;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    return Column(
      crossAxisAlignment:
          end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTextStyles.labelSmall(koro.mutedForeground)),
        Text(AppFormatters.currency(value),
            style: AppTextStyles.numericSmall(koro.foreground)),
      ],
    );
  }
}

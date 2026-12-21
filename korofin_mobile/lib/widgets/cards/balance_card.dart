import 'package:flutter/material.dart';

import '../../data/formatters.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';
import '../common/app_badge.dart';
import 'glass_card.dart';

/// Tarjeta héroe del Dashboard: "BALANCE ACTUAL" en vidrio, saldo enorme con
/// cifras tabulares y resumen de ingresos/gastos debajo. Maneja su propio
/// interruptor de visibilidad (el ojo) para ocultar los montos.
class BalanceCard extends StatefulWidget {
  const BalanceCard({
    super.key,
    required this.balance,
    required this.income,
    required this.expense,
    this.variationPercent,
    this.updatedLabel,
  });

  final double balance;
  final double income;
  final double expense;

  /// Variación porcentual a mostrar en el badge (p. ej. 4.4 → "+4,4 %").
  /// Si es `null` no se muestra el badge.
  final double? variationPercent;

  /// Texto de actualización (p. ej. "Actualizado hace 2 min"). Opcional.
  final String? updatedLabel;

  @override
  State<BalanceCard> createState() => _BalanceCardState();
}

class _BalanceCardState extends State<BalanceCard> {
  bool _hidden = false;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    final double? variation = widget.variationPercent;
    return GlassCard(
      strong: true,
      radius: AppRadii.xl,
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('BALANCE ACTUAL',
                  style: AppTextStyles.caption(koro.mutedForeground)
                      .copyWith(letterSpacing: 1.2)),
              const Spacer(),
              InkWell(
                onTap: () => setState(() => _hidden = !_hidden),
                borderRadius: BorderRadius.circular(AppRadii.pill),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  child: Icon(
                    _hidden
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 20,
                    color: koro.mutedForeground,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              _hidden ? '••••••' : AppFormatters.currency(widget.balance),
              maxLines: 1,
              style: AppTextStyles.numericLarge(koro.foreground),
            ),
          ),
          if (variation != null || widget.updatedLabel != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                if (variation != null)
                  AppBadge(
                    label:
                        '${variation >= 0 ? '+' : ''}${variation.toStringAsFixed(1).replaceAll('.', ',')} %',
                    color: variation >= 0 ? koro.success : koro.danger,
                    icon: variation >= 0
                        ? Icons.trending_up_rounded
                        : Icons.trending_down_rounded,
                  ),
                if (variation != null && widget.updatedLabel != null)
                  const SizedBox(width: AppSpacing.sm),
                if (widget.updatedLabel != null)
                  Flexible(
                    child: Text(widget.updatedLabel!,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.caption(koro.mutedForeground)),
                  ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.xl),
          Row(
            children: [
              Expanded(
                child: _MiniStat(
                  icon: Icons.arrow_downward_rounded,
                  color: koro.success,
                  label: 'Ingresos',
                  amount: widget.income,
                  hidden: _hidden,
                ),
              ),
              Container(width: 1, height: 32, color: koro.border),
              Expanded(
                child: _MiniStat(
                  icon: Icons.arrow_upward_rounded,
                  color: koro.danger,
                  label: 'Gastos',
                  amount: widget.expense,
                  hidden: _hidden,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.icon,
    required this.color,
    required this.label,
    required this.amount,
    required this.hidden,
  });

  final IconData icon;
  final Color color;
  final String label;
  final double amount;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: AppSpacing.xs),
              Text(label,
                  style: AppTextStyles.labelSmall(koro.mutedForeground)),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              hidden ? '••••••' : AppFormatters.currency(amount),
              maxLines: 1,
              style: AppTextStyles.numericSmall(koro.foreground),
            ),
          ),
        ],
      ),
    );
  }
}

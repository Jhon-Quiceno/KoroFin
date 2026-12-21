import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../data/formatters.dart';
import '../../models/debt.dart';
import '../../state/debts/debts_controller.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';
import '../../widgets/cards/glass_card.dart';
import '../../widgets/common/empty_state.dart';
import 'debt_detail_screen.dart';
import 'hub_widgets.dart';
import 'new_debt_sheet.dart';

/// Sub-tab "Deudas" del hub de Deudas (pantalla 5), contra `/api/debts`.
class DebtsTab extends ConsumerWidget {
  const DebtsTab({super.key});

  /// Alta de deuda. Expuesto como estático para que el FAB contextual del
  /// hub (`DebtsHubScreen`) pueda reusarlo sin duplicar el flujo.
  static Future<void> add(BuildContext context, WidgetRef ref) async {
    final DebtFormData? data = await showNewDebtSheet(context);
    if (data == null) return;
    try {
      await ref.read(debtsProvider.notifier).create(
            name: data.name,
            totalAmount: data.totalAmount,
            interestRate: data.interestRate,
            dueDate: data.dueDate,
          );
    } on ApiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<Debt>> debts = ref.watch(debtsProvider);

    return debts.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => _ErrorView(
        message: error is ApiException
            ? error.message
            : 'No se pudieron cargar las deudas.',
        onRetry: () => ref.read(debtsProvider.notifier).refresh(),
      ),
      data: (list) {
        if (list.isEmpty) {
          return RefreshIndicator(
            onRefresh: () => ref.read(debtsProvider.notifier).refresh(),
            child: ListView(
              children: [
                const SizedBox(height: AppSpacing.xxxl),
                EmptyState(
                  icon: Icons.account_balance_wallet_outlined,
                  title: 'Sin deudas activas',
                  description: 'Registrá una deuda para hacerle seguimiento.',
                  child: ElevatedButton(
                    onPressed: () => add(context, ref),
                    child: const Text('Agregar deuda'),
                  ),
                ),
              ],
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: () => ref.read(debtsProvider.notifier).refresh(),
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, 96),
            // +1 por el encabezado "Deudas Activas".
            itemCount: list.length + 1,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
            itemBuilder: (context, index) {
              if (index == 0) {
                return HubSectionHeader(
                  title: 'Deudas Activas',
                  actionLabel: '+ Nueva',
                  onAction: () => add(context, ref),
                );
              }
              final Debt debt = list[index - 1];
              return _DebtCard(
                debt: debt,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => DebtDetailScreen(debtId: debt.id),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

/// Deuda como tarjeta de vidrio con barra de acento: `danger` si vence en una
/// semana o ya venció, `warning` en el resto; `success` si está saldada.
class _DebtCard extends StatelessWidget {
  const _DebtCard({required this.debt, required this.onTap});

  final Debt debt;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final KoroFinColors k = context.koroColors;
    final DateTime? due = debt.dueDate;
    final bool urgent = due != null && hubDaysUntil(due) <= 7;
    final Color accent = debt.isSettled
        ? k.success
        : (urgent ? k.danger : k.warning);

    final List<String> meta = <String>[
      if (due != null) hubDueLabel(due),
      if (debt.interestRate != null)
        '${debt.interestRate!.toStringAsFixed(1)} % TNA',
    ];

    return GlassCard(
      accentColor: accent,
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl, AppSpacing.lg, AppSpacing.lg, AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(debt.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.titleMedium(k.foreground)),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(meta.join(' · '),
                          style: AppTextStyles.bodyMedium(
                              urgent && !debt.isSettled
                                  ? k.danger
                                  : k.mutedForeground)),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Text(AppFormatters.currency(debt.remainingAmount),
                  style: AppTextStyles.numericData(k.foreground)),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          HubProgressBar(value: debt.progress, color: accent),
          const SizedBox(height: AppSpacing.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Pagado ${AppFormatters.currency(debt.paidAmount)}',
                  style: AppTextStyles.labelSmall(k.mutedForeground)),
              Text('Pendiente ${AppFormatters.currency(debt.remainingAmount)}',
                  style: AppTextStyles.labelSmall(k.mutedForeground)),
            ],
          ),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: AppSpacing.lg),
              OutlinedButton(
                  onPressed: onRetry, child: const Text('Reintentar')),
            ],
          ),
        ),
      );
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../data/category_visuals.dart';
import '../../data/formatters.dart';
import '../../models/budget.dart';
import '../../state/budgets/budgets_controller.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';
import '../../widgets/cards/glass_card.dart';
import '../../widgets/common/empty_state.dart';
import '../debts_hub/hub_widgets.dart';
import 'budget_form_sheet.dart';

Color budgetColor(BuildContext context, BudgetLevel level) {
  final koro = context.koroColors;
  return switch (level) {
    BudgetLevel.ok => koro.success,
    BudgetLevel.warning => koro.warning,
    BudgetLevel.exceeded => koro.danger,
  };
}

/// Presupuestos del mes en curso: total y avance por categoría.
class BudgetsScreen extends ConsumerWidget {
  const BudgetsScreen({super.key});

  Future<void> _openForm(BuildContext context, WidgetRef ref,
      [Budget? initial]) async {
    final BudgetFormData? data =
        await showBudgetForm(context, initial: initial);
    if (data == null || !context.mounted) return;
    final BudgetsController controller = ref.read(budgetsProvider.notifier);
    final double? amount = data.amount;
    try {
      if (amount == null) {
        await controller.remove(data.categoryId);
      } else {
        await controller.save(data.categoryId, amount);
      }
    } on ApiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<Budget>> budgets = ref.watch(budgetsProvider);
    Future<void> reload() async {
      ref.invalidate(budgetsProvider);
      try {
        await ref.read(budgetsProvider.future);
      } catch (_) {
        // La pantalla ya muestra el error a partir del estado.
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Presupuestos')),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Nuevo presupuesto',
        onPressed: () => _openForm(context, ref),
        child: const Icon(Icons.add),
      ),
      body: budgets.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(error is ApiException
                  ? error.message
                  : 'No se pudieron cargar los presupuestos.'),
              const SizedBox(height: AppSpacing.lg),
              OutlinedButton(
                  onPressed: reload, child: const Text('Reintentar')),
            ],
          ),
        ),
        data: (List<Budget> list) => RefreshIndicator(
          onRefresh: reload,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, 96),
            children: [
              if (list.isEmpty) ...[
                const SizedBox(height: AppSpacing.xxxl),
                EmptyState(
                  icon: Icons.donut_large_rounded,
                  title: 'Sin presupuestos todavía',
                  description:
                      'Ponle un tope mensual a una categoría y te avisamos '
                      'antes de pasarte.',
                  child: ElevatedButton(
                    onPressed: () => _openForm(context, ref),
                    child: const Text('Agregar presupuesto'),
                  ),
                ),
              ] else ...[
                _TotalCard(budgets: list),
                for (final Budget b in list) ...[
                  const SizedBox(height: AppSpacing.md),
                  _BudgetCard(
                      budget: b, onTap: () => _openForm(context, ref, b)),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TotalCard extends StatelessWidget {
  const _TotalCard({required this.budgets});

  final List<Budget> budgets;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    final double limit = budgets.fold(0, (sum, b) => sum + b.monthlyAmount);
    final double spent = budgets.fold(0, (sum, b) => sum + b.spent);
    return GlassCard(
      strong: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const HubCaption('Gastado este mes'),
          const SizedBox(height: AppSpacing.xs),
          Text(AppFormatters.currency(spent),
              style: AppTextStyles.numericLarge(koro.foreground)),
          Text('de ${AppFormatters.currency(limit)} presupuestados',
              style: AppTextStyles.bodyMedium(koro.mutedForeground)),
        ],
      ),
    );
  }
}

class _BudgetCard extends StatelessWidget {
  const _BudgetCard({required this.budget, required this.onTap});

  final Budget budget;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    final Color color = budgetColor(context, budget.level);
    final double remaining = budget.remaining;
    return GlassCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(CategoryVisuals.iconForName(budget.categoryName),
                  color: CategoryVisuals.colorForName(budget.categoryName)),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(budget.categoryName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.titleMedium(koro.foreground)),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text('${budget.percent} %',
                  style: AppTextStyles.numericSmall(color)),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          HubProgressBar(value: budget.usage, color: color),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '${AppFormatters.currency(budget.spent)} de '
            '${AppFormatters.currency(budget.monthlyAmount)}',
            style: AppTextStyles.labelSmall(koro.mutedForeground),
          ),
          Text(
            remaining >= 0
                ? 'Te quedan ${AppFormatters.currency(remaining)}'
                : 'Te pasaste por ${AppFormatters.currency(-remaining)}',
            style: AppTextStyles.labelSmall(
                remaining >= 0 ? koro.mutedForeground : koro.danger),
          ),
        ],
      ),
    );
  }
}

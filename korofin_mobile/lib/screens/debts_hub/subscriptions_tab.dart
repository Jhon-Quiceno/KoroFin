import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../data/category_visuals.dart';
import '../../data/formatters.dart';
import '../../models/recurring_payment.dart';
import '../../state/recurring/recurring_controller.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';
import '../../widgets/cards/glass_card.dart';
import '../../widgets/common/empty_state.dart';
import 'hub_widgets.dart';
import 'new_subscription_sheet.dart';

/// Sub-tab "Servicios / Suscripciones" del hub de Deudas (pantalla 10), contra
/// `/api/recurring`.
class SubscriptionsTab extends ConsumerWidget {
  const SubscriptionsTab({super.key});

  static Future<void> _guard(
      BuildContext context, Future<void> Function() action) async {
    try {
      await action();
    } on ApiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  /// Alta de servicio. Expuesto como estático para que el FAB contextual del
  /// hub (`DebtsHubScreen`) pueda reusarlo sin duplicar el flujo.
  static Future<void> add(BuildContext context, WidgetRef ref) async {
    final RecurringFormData? data = await showNewSubscriptionSheet(context);
    if (data == null || !context.mounted) return;
    await _guard(
      context,
      () => ref.read(recurringPaymentsProvider.notifier).create(
            name: data.name,
            amount: data.amount,
            frequency: data.frequency,
            firstPaymentDate: data.firstPaymentDate,
          ),
    );
  }

  Future<void> _edit(
      BuildContext context, WidgetRef ref, RecurringPayment p) async {
    final RecurringFormData? data =
        await showNewSubscriptionSheet(context, initial: p);
    if (data == null || !context.mounted) return;
    await _guard(
      context,
      () => ref.read(recurringPaymentsProvider.notifier).edit(
            p.id,
            name: data.name,
            amount: data.amount,
            frequency: data.frequency,
          ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<RecurringPayment>> payments =
        ref.watch(recurringPaymentsProvider);
    final notifier = ref.read(recurringPaymentsProvider.notifier);

    return payments.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => _ErrorView(
        message: error is ApiException
            ? error.message
            : 'No se pudieron cargar los servicios.',
        onRetry: notifier.refresh,
      ),
      data: (list) {
        if (list.isEmpty) {
          return RefreshIndicator(
            onRefresh: notifier.refresh,
            child: ListView(children: [
              const SizedBox(height: AppSpacing.xxxl),
              EmptyState(
                icon: Icons.subscriptions_outlined,
                title: 'Sin servicios registrados',
                description:
                    'Agregá tus pagos recurrentes para no olvidarlos.',
                child: ElevatedButton(
                    onPressed: () => add(context, ref),
                    child: const Text('Agregar servicio')),
              ),
            ]),
          );
        }
        return RefreshIndicator(
          onRefresh: notifier.refresh,
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, 96),
            // Encabezado al inicio y botón "Vincular nuevo servicio" al final.
            itemCount: list.length + 2,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
            itemBuilder: (context, index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: _SubscriptionsHeader(total: _monthlyTotal(list)),
                );
              }
              if (index == list.length + 1) {
                return Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: OutlinedButton.icon(
                    onPressed: () => add(context, ref),
                    icon: const Icon(Icons.add_link, size: 18),
                    label: const Text('Vincular nuevo servicio'),
                  ),
                );
              }
              final RecurringPayment p = list[index - 1];
              return Dismissible(
                key: ValueKey<int>(p.id),
                direction: DismissDirection.endToStart,
                background: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadii.lg),
                  child: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: AppSpacing.lg),
                    color: context.koroColors.danger.withValues(alpha: 0.15),
                    child: Icon(Icons.delete_outline,
                        color: context.koroColors.danger),
                  ),
                ),
                confirmDismiss: (_) => showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: Text('¿Borrar "${p.name}"?'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.of(context).pop(false),
                          child: const Text('Cancelar')),
                      FilledButton(
                          onPressed: () => Navigator.of(context).pop(true),
                          child: const Text('Borrar')),
                    ],
                  ),
                ),
                onDismissed: (_) =>
                    _guard(context, () => notifier.remove(p.id)),
                child: _SubscriptionRow(
                  payment: p,
                  onTap: () => _edit(context, ref, p),
                  onPay: () => _guard(context, () => notifier.pay(p.id)),
                  onToggle: () =>
                      _guard(context, () => notifier.toggle(p.id)),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

/// Total mensual de los servicios activos (los semanales se prorratean a 52/12).
double _monthlyTotal(List<RecurringPayment> list) {
  double total = 0;
  for (final RecurringPayment p in list) {
    if (!p.isActive) continue;
    total += p.frequency == RecurringFrequency.weekly
        ? p.amount * 52 / 12
        : p.amount;
  }
  return total;
}

class _SubscriptionsHeader extends StatelessWidget {
  const _SubscriptionsHeader({required this.total});

  final double total;

  @override
  Widget build(BuildContext context) {
    final KoroFinColors k = context.koroColors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        const Expanded(child: HubSectionHeader(title: 'Suscripciones')),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const HubCaption('Total mensual'),
            const SizedBox(height: 2),
            Text(AppFormatters.currency(total),
                style: AppTextStyles.numericData(k.foreground)),
          ],
        ),
      ],
    );
  }
}

/// Fila de pago recurrente en vidrio: ícono de color, nombre, próximo cobro y
/// monto, con "Pagar" y el switch de activo/pausado.
class _SubscriptionRow extends StatelessWidget {
  const _SubscriptionRow({
    required this.payment,
    required this.onPay,
    required this.onToggle,
    required this.onTap,
  });

  final RecurringPayment payment;
  final VoidCallback onPay;
  final VoidCallback onToggle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final KoroFinColors k = context.koroColors;
    final Color color = CategoryVisuals.colorForName(payment.name);
    final int days = hubDaysUntil(payment.nextPaymentDate);
    final Color dueColor = payment.isDueSoon ? k.warning : k.mutedForeground;

    return Opacity(
      opacity: payment.isActive ? 1 : 0.55,
      child: GlassCard(
        onTap: onTap,
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(AppRadii.lg - AppSpacing.md),
              ),
              child: Icon(CategoryVisuals.iconForName(payment.name),
                  size: 20, color: color),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(payment.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.titleMedium(k.foreground)),
                  const SizedBox(height: 2),
                  Text(
                    days <= 7
                        ? hubNextPaymentLabel(payment.nextPaymentDate)
                        : '${payment.frequency.label} · '
                            '${AppFormatters.shortDate(payment.nextPaymentDate)}',
                    style: AppTextStyles.labelSmall(dueColor),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(AppFormatters.currency(payment.amount),
                    style: AppTextStyles.numericSmall(k.foreground)),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (payment.isActive)
                      TextButton(
                        onPressed: onPay,
                        style: TextButton.styleFrom(
                          foregroundColor: k.foreground,
                          padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.sm),
                          minimumSize: const Size(48, 40),
                        ),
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

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});
  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: AppSpacing.lg),
            OutlinedButton(
                onPressed: onRetry, child: const Text('Reintentar')),
          ]),
        ),
      );
}

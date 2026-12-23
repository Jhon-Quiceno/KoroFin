import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../data/formatters.dart';
import '../../models/account.dart';
import '../../state/accounts/accounts_controller.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';
import '../../widgets/cards/glass_card.dart';
import '../debts_hub/hub_widgets.dart';
import 'account_actions.dart';
import 'account_form_sheet.dart';
import 'account_visuals.dart';
import 'adjustment_sheet.dart';

/// Detalle de una cuenta: saldo, meta, acciones y su libro de movimientos.
class AccountDetailScreen extends ConsumerWidget {
  const AccountDetailScreen({super.key, required this.accountId});

  final int accountId;

  Future<void> _edit(
      BuildContext context, WidgetRef ref, Account account) async {
    final AccountFormData? data =
        await showAccountForm(context, initial: account);
    if (data == null || !context.mounted) return;
    await runAccountAction(
      context,
      () => ref.read(accountsProvider.notifier).edit(
            accountId,
            name: data.name,
            bank: data.bank,
            lastFour: data.lastFour,
            targetAmount: data.targetAmount,
            targetDate: data.targetDate,
          ),
    );
  }

  Future<void> _adjust(
      BuildContext context, WidgetRef ref, Account account) async {
    final AdjustmentFormData? data =
        await showAdjustmentSheet(context, account: account);
    if (data == null || !context.mounted) return;
    await runAccountAction(
      context,
      () => ref.read(accountsProvider.notifier).adjust(
            accountId,
            credit: data.credit,
            amount: data.amount,
            note: data.note,
          ),
    );
  }

  Future<void> _toggleArchived(
      BuildContext context, WidgetRef ref, Account account) async {
    final bool archive = !account.archived;
    if (archive && account.currentBalance > 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Para archivarla, primero deja la cuenta en cero.')));
      return;
    }
    await runAccountAction(
      context,
      () => ref
          .read(accountsProvider.notifier)
          .setArchived(account, archived: archive),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<AccountDetail> detail =
        ref.watch(accountDetailProvider(accountId));
    // Mantiene cargada la lista de cuentas que necesita el traspaso.
    ref.watch(accountsProvider);
    final koro = context.koroColors;
    final Account? loaded = detail.valueOrNull?.account;

    return Scaffold(
      appBar: AppBar(
        title: Text(loaded?.name ?? 'Cuenta'),
        actions: [
          if (loaded != null) ...[
            IconButton(
              tooltip: 'Editar',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _edit(context, ref, loaded),
            ),
            IconButton(
              tooltip: loaded.archived ? 'Reactivar' : 'Archivar',
              icon: Icon(loaded.archived
                  ? Icons.unarchive_outlined
                  : Icons.archive_outlined),
              onPressed: () => _toggleArchived(context, ref, loaded),
            ),
          ],
        ],
      ),
      body: detail.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(error is ApiException
                  ? error.message
                  : 'No se pudo cargar la cuenta.'),
              const SizedBox(height: AppSpacing.lg),
              OutlinedButton(
                onPressed: () =>
                    ref.invalidate(accountDetailProvider(accountId)),
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
        data: (AccountDetail data) {
          final Account account = data.account;
          return RefreshIndicator(
            onRefresh: () =>
                ref.refresh(accountDetailProvider(accountId).future),
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                GlassCard(
                  strong: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      HubCaption(account.archived ? 'Archivada' : 'Saldo'),
                      const SizedBox(height: AppSpacing.xs),
                      Text(AppFormatters.currency(account.currentBalance),
                          style: AppTextStyles.numericLarge(koro.foreground)),
                      const SizedBox(height: AppSpacing.xs),
                      Text(accountSubtitle(account),
                          style:
                              AppTextStyles.bodyMedium(koro.mutedForeground)),
                      if (account.progress != null) ...[
                        const SizedBox(height: AppSpacing.lg),
                        SavingsGoal(account: account),
                      ],
                    ],
                  ),
                ),
                if (!account.archived) ...[
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => startTransfer(context, ref,
                              fromAccountId: accountId),
                          icon: const Icon(Icons.swap_horiz_rounded),
                          label: const Text('Mover'),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _adjust(context, ref, account),
                          icon: const Icon(Icons.tune_rounded),
                          label: const Text('Ajustar'),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: AppSpacing.xxxl),
                Text('Movimientos',
                    style: AppTextStyles.titleLarge(koro.foreground)),
                const SizedBox(height: AppSpacing.md),
                if (data.movements.isEmpty)
                  const Text('Sin movimientos todavía.')
                else
                  for (final AccountMovement m in data.movements)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: _LedgerRow(movement: m),
                    ),
                if (data.hasMore)
                  Text(
                    'Se muestran los ${data.movements.length} más recientes.',
                    textAlign: TextAlign.center,
                    style: AppTextStyles.bodyMedium(koro.mutedForeground),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _LedgerRow extends StatelessWidget {
  const _LedgerRow({required this.movement});

  final AccountMovement movement;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    final bool credit = movement.type.isCredit;
    final Color color = credit ? koro.success : koro.danger;
    final String? description = movement.description;
    final bool described = description != null && description.isNotEmpty;
    final String date = AppFormatters.longDate(movement.date);
    return GlassCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: color.withValues(alpha: 0.15),
            child: Icon(credit ? Icons.south_west : Icons.north_east,
                color: color, size: 18),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  described ? description : movement.type.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyLarge(koro.foreground),
                ),
                Text(
                  described ? '${movement.type.label} · $date' : date,
                  style: AppTextStyles.bodyMedium(koro.mutedForeground),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            '${credit ? '+' : '-'}${AppFormatters.currency(movement.amount)}',
            style: AppTextStyles.numericSmall(color),
          ),
        ],
      ),
    );
  }
}

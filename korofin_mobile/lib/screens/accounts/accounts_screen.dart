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
import '../../widgets/common/empty_state.dart';
import '../debts_hub/hub_widgets.dart';
import 'account_actions.dart';
import 'account_detail_screen.dart';
import 'account_form_sheet.dart';
import 'account_visuals.dart';

/// Cuentas del usuario: efectivo, bancos, tarjetas débito y ahorros, con el
/// total disponible y los traspasos entre ellas.
class AccountsScreen extends ConsumerWidget {
  const AccountsScreen({super.key});

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final AccountFormData? data = await showAccountForm(context);
    if (data == null || !context.mounted) return;
    await runAccountAction(
      context,
      () => ref.read(accountsProvider.notifier).create(
            name: data.name,
            type: data.type,
            bank: data.bank,
            lastFour: data.lastFour,
            initialBalance: data.initialBalance,
            targetAmount: data.targetAmount,
            targetDate: data.targetDate,
          ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<Account>> accounts = ref.watch(accountsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Cuentas y ahorros')),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Nueva cuenta',
        onPressed: () => _create(context, ref),
        child: const Icon(Icons.add),
      ),
      body: accounts.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  error is ApiException
                      ? error.message
                      : 'No se pudieron cargar las cuentas.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.lg),
                OutlinedButton(
                  onPressed: () =>
                      ref.read(accountsProvider.notifier).refresh(),
                  child: const Text('Reintentar'),
                ),
              ],
            ),
          ),
        ),
        data: (List<Account> all) => RefreshIndicator(
          onRefresh: () => ref.read(accountsProvider.notifier).refresh(),
          child: all.isEmpty
              ? ListView(
                  children: [
                    const SizedBox(height: AppSpacing.xxxl),
                    EmptyState(
                      icon: Icons.savings_outlined,
                      title: 'Sin cuentas todavía',
                      description:
                          'Registra tu efectivo, banco, tarjeta débito o '
                          'ahorros para saber de dónde sale y a dónde va tu '
                          'dinero.',
                      child: ElevatedButton(
                        onPressed: () => _create(context, ref),
                        child: const Text('Agregar cuenta'),
                      ),
                    ),
                  ],
                )
              : _AccountsList(accounts: all),
        ),
      ),
    );
  }
}

class _AccountsList extends ConsumerWidget {
  const _AccountsList({required this.accounts});

  final List<Account> accounts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final koro = context.koroColors;
    final List<Account> active =
        accounts.where((a) => !a.archived).toList(growable: false);
    final List<Account> archived =
        accounts.where((a) => a.archived).toList(growable: false);

    return ListView(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, 96),
      children: [
        GlassCard(
          strong: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const HubCaption('Total disponible'),
              const SizedBox(height: AppSpacing.xs),
              Text(AppFormatters.currency(activeAccountsTotal(active)),
                  style: AppTextStyles.numericLarge(koro.foreground)),
              const SizedBox(height: AppSpacing.lg),
              OutlinedButton.icon(
                onPressed: () => startTransfer(context, ref),
                icon: const Icon(Icons.swap_horiz_rounded),
                label: const Text('Mover entre cuentas'),
              ),
            ],
          ),
        ),
        for (final Account a in active) ...[
          const SizedBox(height: AppSpacing.md),
          _AccountCard(account: a),
        ],
        if (archived.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xxxl),
          const HubSectionHeader(title: 'Archivadas'),
          for (final Account a in archived) ...[
            const SizedBox(height: AppSpacing.md),
            _AccountCard(account: a),
          ],
        ],
      ],
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.account});

  final Account account;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    return GlassCard(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AccountDetailScreen(accountId: account.id),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(accountIcon(account.type), color: koro.mutedForeground),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(account.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.titleMedium(koro.foreground)),
                    Text(accountSubtitle(account),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.bodyMedium(koro.mutedForeground)),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Text(AppFormatters.currency(account.currentBalance),
                  style: AppTextStyles.numericData(koro.foreground)),
            ],
          ),
          if (account.progress != null) ...[
            const SizedBox(height: AppSpacing.lg),
            SavingsGoal(account: account),
          ],
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../data/formatters.dart';
import '../../models/account.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';
import '../debts_hub/hub_widgets.dart';

IconData accountIcon(AccountType type) => switch (type) {
      AccountType.cash => Icons.payments_outlined,
      AccountType.bank => Icons.account_balance_outlined,
      AccountType.debitCard => Icons.credit_card_outlined,
      AccountType.savings => Icons.savings_outlined,
    };

/// "Tarjeta débito · Bancolombia · •••• 1234".
String accountSubtitle(Account account) => <String>[
      account.type.label,
      if (account.bank != null && account.bank!.isNotEmpty) account.bank!,
      if (account.lastFour != null) '•••• ${account.lastFour}',
    ].join(' · ');

/// Suma de lo disponible en las cuentas activas.
double activeAccountsTotal(Iterable<Account> accounts) => accounts
    .where((Account a) => !a.archived)
    .fold<double>(0, (double sum, Account a) => sum + a.currentBalance);

/// Avance de una cuenta de ahorro hacia su meta.
class SavingsGoal extends StatelessWidget {
  const SavingsGoal({super.key, required this.account});

  final Account account;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    final double progress = account.progress ?? 0;
    final DateTime? date = account.targetDate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HubProgressBar(value: progress, color: koro.success),
        const SizedBox(height: AppSpacing.sm),
        Text(
          '${(progress * 100).floor()} % de '
          '${AppFormatters.currency(account.targetAmount ?? 0)}'
          '${date == null ? '' : ' · para el ${AppFormatters.longDate(date)}'}',
          style: AppTextStyles.labelSmall(koro.mutedForeground),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/formatters.dart';
import '../../models/account.dart';
import '../../state/accounts/accounts_controller.dart';
import '../../theme/app_spacing.dart';

/// Selector opcional de la cuenta de la que sale un gasto o a la que entra un
/// ingreso. Sin cuentas activas (o si no cargaron) no aparece.
///
/// Arranca en "Sin cuenta" a propósito: preseleccionar una movería saldo real
/// sin que el usuario lo haya decidido, y el libro no permite deshacerlo.
class AccountLinkField extends ConsumerWidget {
  const AccountLinkField({
    super.key,
    required this.label,
    required this.accountId,
    required this.onChanged,
  });

  final String label;
  final int? accountId;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<Account> active =
        (ref.watch(accountsProvider).valueOrNull ?? const <Account>[])
            .where((Account a) => !a.archived)
            .toList(growable: false);
    if (active.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: InputDecorator(
        decoration: InputDecoration(labelText: label),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<int?>(
            key: const ValueKey<String>('account-link'),
            isDense: true,
            isExpanded: true,
            value: active.any((a) => a.id == accountId) ? accountId : null,
            items: [
              const DropdownMenuItem<int?>(
                  value: null, child: Text('Sin cuenta')),
              for (final Account a in active)
                DropdownMenuItem<int?>(
                  value: a.id,
                  child: Text(
                    '${a.name} · ${AppFormatters.currency(a.currentBalance)}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: onChanged,
          ),
        ),
      ),
    );
  }
}

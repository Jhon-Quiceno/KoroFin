import 'package:flutter/material.dart';

import '../../core/format/amount_input_formatter.dart';
import '../../data/formatters.dart';
import '../../models/account.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';
import '../debts_hub/hub_widgets.dart';

typedef TransferFormData = ({
  int fromAccountId,
  int toAccountId,
  double amount,
  String? description,
});

/// Modal para mover dinero entre dos cuentas activas. [accounts] debe traer al
/// menos dos.
Future<TransferFormData?> showTransferSheet(
  BuildContext context, {
  required List<Account> accounts,
  int? fromAccountId,
}) =>
    showModalBottomSheet<TransferFormData>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      clipBehavior: Clip.antiAlias,
      shape: hubSheetShape,
      builder: (context) =>
          _TransferSheet(accounts: accounts, fromAccountId: fromAccountId),
    );

class _TransferSheet extends StatefulWidget {
  const _TransferSheet({required this.accounts, this.fromAccountId});

  final List<Account> accounts;
  final int? fromAccountId;

  @override
  State<_TransferSheet> createState() => _TransferSheetState();
}

class _TransferSheetState extends State<_TransferSheet> {
  late int? _fromId = widget.fromAccountId;
  int? _toId;
  final TextEditingController _amount = TextEditingController();
  final TextEditingController _description = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    super.dispose();
  }

  void _submit() {
    final int? fromId = _fromId;
    final int? toId = _toId;
    if (fromId == null || toId == null) {
      setState(() => _error = 'Elige la cuenta de origen y la de destino.');
      return;
    }
    final double amount = parseFormattedAmount(_amount.text) ?? 0;
    if (amount <= 0) {
      setState(() => _error = 'Escribe un monto mayor a cero.');
      return;
    }
    final Account from = widget.accounts.firstWhere((a) => a.id == fromId);
    if (amount > from.currentBalance) {
      setState(() => _error = 'Saldo insuficiente: ${from.name} tiene '
          '${AppFormatters.currency(from.currentBalance)}.');
      return;
    }
    final String description = _description.text.trim();
    Navigator.of(context).pop((
      fromAccountId: fromId,
      toAccountId: toId,
      amount: amount,
      description: description.isEmpty ? null : description,
    ));
  }

  Widget _picker({
    required String label,
    required int? value,
    required int? excluded,
    required ValueChanged<int?> onChanged,
  }) =>
      InputDecorator(
        decoration: InputDecoration(labelText: label),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<int>(
            key: ValueKey<String>('transfer-$label'),
            isDense: true,
            isExpanded: true,
            value: value,
            hint: const Text('Elige una cuenta'),
            items: [
              for (final Account a in widget.accounts)
                if (a.id != excluded)
                  DropdownMenuItem(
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
      );

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    return HubSheetSurface(
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg,
              AppSpacing.lg + MediaQuery.of(context).viewInsets.bottom),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Mover entre cuentas',
                    style: AppTextStyles.titleLarge(koro.foreground)),
                const SizedBox(height: AppSpacing.xs),
                Text('No cuenta como gasto ni como ingreso.',
                    style: AppTextStyles.bodyMedium(koro.mutedForeground)),
                const SizedBox(height: AppSpacing.lg),
                _picker(
                  label: 'Desde',
                  value: _fromId,
                  excluded: _toId,
                  onChanged: (id) => setState(() => _fromId = id),
                ),
                const SizedBox(height: AppSpacing.md),
                _picker(
                  label: 'Hacia',
                  value: _toId,
                  excluded: _fromId,
                  onChanged: (id) => setState(() => _toId = id),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _amount,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: const [AmountInputFormatter()],
                  decoration: const InputDecoration(labelText: 'Monto'),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _description,
                  maxLength: 255,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                      labelText: 'Descripción (opcional)', counterText: ''),
                ),
                if (_error != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  Text(_error!, style: AppTextStyles.bodyMedium(koro.danger)),
                ],
                const SizedBox(height: AppSpacing.lg),
                ElevatedButton(
                    onPressed: _submit, child: const Text('Mover dinero')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

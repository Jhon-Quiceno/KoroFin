import 'package:flutter/material.dart';

import '../../core/format/amount_input_formatter.dart';
import '../../data/formatters.dart';
import '../../models/account.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';
import '../debts_hub/hub_widgets.dart';

typedef AdjustmentFormData = ({bool credit, double amount, String note});

/// Modal para corregir a mano el saldo de una cuenta. La nota es obligatoria:
/// el libro no se edita, así que debe quedar escrito por qué se ajustó.
Future<AdjustmentFormData?> showAdjustmentSheet(
  BuildContext context, {
  required Account account,
}) =>
    showModalBottomSheet<AdjustmentFormData>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      clipBehavior: Clip.antiAlias,
      shape: hubSheetShape,
      builder: (context) => _AdjustmentSheet(account: account),
    );

class _AdjustmentSheet extends StatefulWidget {
  const _AdjustmentSheet({required this.account});

  final Account account;

  @override
  State<_AdjustmentSheet> createState() => _AdjustmentSheetState();
}

class _AdjustmentSheetState extends State<_AdjustmentSheet> {
  bool _credit = true;
  final TextEditingController _amount = TextEditingController();
  final TextEditingController _note = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _submit() {
    final double amount = parseFormattedAmount(_amount.text) ?? 0;
    final String note = _note.text.trim();
    if (amount <= 0) {
      setState(() => _error = 'Escribe un monto mayor a cero.');
      return;
    }
    if (!_credit && amount > widget.account.currentBalance) {
      setState(() => _error = 'No puedes restar más que el saldo actual.');
      return;
    }
    if (note.isEmpty) {
      setState(() => _error = 'Escribe el motivo del ajuste.');
      return;
    }
    Navigator.of(context).pop((credit: _credit, amount: amount, note: note));
  }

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
                Text('Ajustar saldo',
                    style: AppTextStyles.titleLarge(koro.foreground)),
                const SizedBox(height: AppSpacing.xs),
                Text(
                    'Saldo actual: '
                    '${AppFormatters.currency(widget.account.currentBalance)}',
                    style: AppTextStyles.bodyMedium(koro.mutedForeground)),
                const SizedBox(height: AppSpacing.lg),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('Sumar')),
                    ButtonSegment(value: false, label: Text('Restar')),
                  ],
                  selected: {_credit},
                  onSelectionChanged: (s) => setState(() => _credit = s.first),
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
                  controller: _note,
                  maxLength: 255,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                      labelText: 'Motivo', counterText: ''),
                ),
                if (_error != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  Text(_error!, style: AppTextStyles.bodyMedium(koro.danger)),
                ],
                const SizedBox(height: AppSpacing.lg),
                ElevatedButton(
                    onPressed: _submit, child: const Text('Guardar ajuste')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

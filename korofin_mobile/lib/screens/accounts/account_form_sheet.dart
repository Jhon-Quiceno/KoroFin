import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/format/amount_input_formatter.dart';
import '../../data/formatters.dart';
import '../../models/account.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';
import '../debts_hub/hub_widgets.dart';

typedef AccountFormData = ({
  String name,
  AccountType type,
  String? bank,
  String? lastFour,
  double? initialBalance,
  double? targetAmount,
  DateTime? targetDate,
});

/// Modal para crear o editar una cuenta. En edición no se piden tipo ni saldo:
/// el tipo es inmutable y el saldo solo cambia con movimientos.
Future<AccountFormData?> showAccountForm(BuildContext context,
        {Account? initial}) =>
    showModalBottomSheet<AccountFormData>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      clipBehavior: Clip.antiAlias,
      shape: hubSheetShape,
      builder: (context) => _AccountFormSheet(initial: initial),
    );

class _AccountFormSheet extends StatefulWidget {
  const _AccountFormSheet({this.initial});

  final Account? initial;

  @override
  State<_AccountFormSheet> createState() => _AccountFormSheetState();
}

class _AccountFormSheetState extends State<_AccountFormSheet> {
  late final TextEditingController _name =
      TextEditingController(text: widget.initial?.name ?? '');
  late final TextEditingController _bank =
      TextEditingController(text: widget.initial?.bank ?? '');
  late final TextEditingController _lastFour =
      TextEditingController(text: widget.initial?.lastFour ?? '');
  final TextEditingController _balance = TextEditingController();
  late final TextEditingController _target = TextEditingController(
      text: widget.initial?.targetAmount == null
          ? ''
          : amountFieldText(widget.initial!.targetAmount!));

  late AccountType _type = widget.initial?.type ?? AccountType.bank;
  late DateTime? _targetDate = widget.initial?.targetDate;
  String? _error;

  bool get _isEdit => widget.initial != null;
  bool get _hasBank => _type != AccountType.cash;
  bool get _isSavings => _type == AccountType.savings;

  @override
  void dispose() {
    _name.dispose();
    _bank.dispose();
    _lastFour.dispose();
    _balance.dispose();
    _target.dispose();
    super.dispose();
  }

  Future<void> _pickTargetDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _targetDate ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _targetDate = picked);
  }

  void _submit() {
    final String name = _name.text.trim();
    final String bank = _bank.text.trim();
    final String lastFour = _lastFour.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Escribe un nombre para la cuenta.');
      return;
    }
    if (_hasBank && lastFour.isNotEmpty && lastFour.length != 4) {
      setState(() => _error = 'Los últimos dígitos deben ser 4 números.');
      return;
    }
    final double? target =
        _isSavings ? parseFormattedAmount(_target.text) : null;
    if (target != null && target <= 0) {
      setState(() => _error = 'La meta debe ser mayor a cero.');
      return;
    }
    Navigator.of(context).pop((
      name: name,
      type: _type,
      bank: _hasBank && bank.isNotEmpty ? bank : null,
      lastFour: _hasBank && lastFour.isNotEmpty ? lastFour : null,
      initialBalance: _isEdit ? null : parseFormattedAmount(_balance.text),
      targetAmount: target,
      targetDate: _isSavings ? _targetDate : null,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    const SizedBox gap = SizedBox(height: AppSpacing.md);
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
                Text(_isEdit ? 'Editar cuenta' : 'Nueva cuenta',
                    style: AppTextStyles.titleLarge(koro.foreground)),
                const SizedBox(height: AppSpacing.lg),
                if (!_isEdit) ...[
                  InputDecorator(
                    decoration: const InputDecoration(labelText: 'Tipo'),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<AccountType>(
                        isExpanded: true,
                        isDense: true,
                        value: _type,
                        items: [
                          for (final AccountType t in AccountType.values)
                            DropdownMenuItem(value: t, child: Text(t.label)),
                        ],
                        onChanged: (t) => setState(() => _type = t ?? _type),
                      ),
                    ),
                  ),
                  gap,
                ],
                TextField(
                  controller: _name,
                  maxLength: 100,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                      labelText: 'Nombre', counterText: ''),
                ),
                if (_hasBank) ...[
                  gap,
                  TextField(
                    controller: _bank,
                    maxLength: 100,
                    decoration: const InputDecoration(
                        labelText: 'Banco (opcional)', counterText: ''),
                  ),
                  gap,
                  TextField(
                    controller: _lastFour,
                    maxLength: 4,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                        labelText: 'Últimos 4 dígitos (opcional)',
                        counterText: ''),
                  ),
                ],
                if (!_isEdit) ...[
                  gap,
                  TextField(
                    controller: _balance,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: const [AmountInputFormatter()],
                    decoration: const InputDecoration(
                      labelText: 'Saldo actual (opcional)',
                      helperText: 'Cuánto dinero tiene hoy la cuenta',
                    ),
                  ),
                ],
                if (_isSavings) ...[
                  gap,
                  TextField(
                    controller: _target,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: const [AmountInputFormatter()],
                    decoration: const InputDecoration(
                        labelText: 'Meta de ahorro (opcional)'),
                  ),
                  gap,
                  InkWell(
                    borderRadius: BorderRadius.circular(AppRadii.md),
                    onTap: _pickTargetDate,
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'Fecha de la meta (opcional)',
                        suffixIcon: _targetDate == null
                            ? null
                            : IconButton(
                                tooltip: 'Quitar fecha',
                                icon: const Icon(Icons.close_rounded, size: 18),
                                onPressed: () =>
                                    setState(() => _targetDate = null),
                              ),
                      ),
                      child: Text(
                        _targetDate == null
                            ? 'Sin fecha'
                            : AppFormatters.longDate(_targetDate!),
                        style: AppTextStyles.bodyLarge(koro.foreground),
                      ),
                    ),
                  ),
                ],
                if (_error != null) ...[
                  gap,
                  Text(_error!, style: AppTextStyles.bodyMedium(koro.danger)),
                ],
                const SizedBox(height: AppSpacing.lg),
                ElevatedButton(
                    onPressed: _submit, child: const Text('Guardar cuenta')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../data/category_visuals.dart';
import '../../core/format/amount_input_formatter.dart';
import '../../data/formatters.dart';
import '../../models/account.dart';
import '../../models/ai.dart';
import '../../models/category.dart';
import '../../models/movement.dart';
import '../../state/accounts/accounts_controller.dart';
import '../../state/ai/ai_controller.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';
import '../categories/category_picker_sheet.dart';
import 'account_link_field.dart';
import 'expense_link_fields.dart';

/// Resultado del formulario: el tipo final (puede haber cambiado con el toggle
/// de Quick-Add) y el borrador a persistir.
typedef MovementFormResult = ({MovementType type, MovementDraft draft});

/// Bottom sheet de alta/edición compartido por Gastos e Ingresos, y reusado por
/// Quick-Add con el toggle Ingreso/Gasto activo.
Future<MovementFormResult?> showTransactionForm(
  BuildContext context, {
  required MovementType type,
  Movement? initial,
  bool allowTypeToggle = false,
  bool allowLinks = true,
}) {
  return showModalBottomSheet<MovementFormResult>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _TransactionFormSheet(
      type: type,
      initial: initial,
      allowTypeToggle: allowTypeToggle,
      allowLinks: allowLinks,
    ),
  );
}

class _TransactionFormSheet extends ConsumerStatefulWidget {
  const _TransactionFormSheet({
    required this.type,
    required this.allowTypeToggle,
    required this.allowLinks,
    this.initial,
  });

  final MovementType type;
  final Movement? initial;
  final bool allowTypeToggle;

  /// `false` al editar un movimiento existente: el enlace con tarjeta, deuda o
  /// cuenta solo se define al crearlo.
  final bool allowLinks;

  @override
  ConsumerState<_TransactionFormSheet> createState() =>
      _TransactionFormSheetState();
}

class _TransactionFormSheetState extends ConsumerState<_TransactionFormSheet> {
  late MovementType _type = widget.initial?.type ?? widget.type;
  late final TextEditingController _amount = TextEditingController(
    // Monto 0 = borrador sin monto (por ejemplo, un envío de Nequi que no lo
    // informa): el campo arranca vacío para que el usuario lo escriba.
    text: widget.initial != null && widget.initial!.amount != 0
        ? amountFieldText(widget.initial!.amount)
        : '',
  );
  late final TextEditingController _description =
      TextEditingController(text: widget.initial?.description ?? '');

  late DateTime _date = widget.initial?.date ?? DateTime.now();
  late PaymentMethod _paymentMethod =
      widget.initial?.paymentMethod ?? PaymentMethod.cash;

  int? _cardId;
  int? _debtId;
  int? _accountId;
  final TextEditingController _installments = TextEditingController();

  int? _categoryId;
  String? _categoryName;
  String? _error;
  bool _suggesting = false;
  bool _confirming = false;

  bool get _isExpense => _type == MovementType.expense;

  /// Movimiento ya enlazado a un libro: el backend no deja cambiar monto,
  /// fecha ni medio de pago (solo descripción y categoría).
  bool get _locked => widget.initial?.isLinked ?? false;
  bool get _isCredit => _paymentMethod == PaymentMethod.creditCard;
  bool get _showLinks => _isExpense && widget.allowLinks && !_locked;

  /// Un gasto a crédito no sale de una cuenta; el resto, y todo ingreso, puede.
  bool get _showAccount =>
      widget.allowLinks && !_locked && !(_isExpense && _isCredit);

  Future<void> _suggestCategory() async {
    final String description = _description.text.trim();
    if (description.isEmpty) {
      setState(() => _error = 'Escribí una descripción para que la IA sugiera.');
      return;
    }
    setState(() {
      _suggesting = true;
      _error = null;
    });
    try {
      final CategorySuggestion s =
          await ref.read(aiRepositoryProvider).categorize(
                description: description,
                amount: _parsedAmount,
                type: _isExpense ? CategoryKind.expense : CategoryKind.income,
              );
      if (!mounted) return;
      if (s.hasSuggestion) {
        setState(() {
          _categoryId = s.categoryId;
          _categoryName = s.categoryName;
        });
      } else {
        setState(() => _error = 'La IA no encontró una categoría clara.');
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _suggesting = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _categoryId = widget.initial?.categoryId;
    _categoryName = widget.initial?.categoryName;
    // El formulario compara contra el saldo: si ya estaba en memoria puede
    // estar viejo, así que se pide de nuevo al abrir.
    if (widget.allowLinks && ref.exists(accountsProvider)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.invalidate(accountsProvider);
      });
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    _installments.dispose();
    super.dispose();
  }

  double? get _parsedAmount {
    final double? value = parseFormattedAmount(_amount.text);
    return (value == null || value <= 0) ? null : value;
  }

  Future<void> _pickCategory() async {
    final Category? picked = await showCategoryPicker(
      context,
      kind: _isExpense ? CategoryKind.expense : CategoryKind.income,
    );
    if (picked != null) {
      setState(() {
        _categoryId = picked.id;
        _categoryName = picked.name;
      });
    }
  }

  void _changePaymentMethod(PaymentMethod? method) {
    if (method == null) return;
    setState(() {
      _paymentMethod = method;
      // Crédito excluye deuda y cuenta: lo que no aplica se limpia.
      if (method == PaymentMethod.creditCard) {
        _debtId = null;
        _accountId = null;
      } else {
        _cardId = null;
        _installments.clear();
      }
    });
  }

  Future<void> _pickDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(), // el backend rechaza fechas futuras
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _submit() async {
    final Movement? initial = widget.initial;
    final double? amount = _locked ? initial!.amount : _parsedAmount;
    if (amount == null) {
      setState(() => _error = 'Ingresá un monto válido mayor a cero.');
      return;
    }
    int? cardId;
    int? installmentCount;
    int? debtId;
    if (_showLinks) {
      if (_isCredit) {
        if (_cardId == null) {
          setState(() => _error = 'Elegí la tarjeta con la que pagaste.');
          return;
        }
        cardId = _cardId;
        final String raw = _installments.text.trim();
        if (raw.isNotEmpty) {
          final int? parsed = int.tryParse(raw);
          if (parsed == null || parsed < 2) {
            setState(() =>
                _error = 'Las cuotas deben ser un número entero de 2 o más.');
            return;
          }
          installmentCount = parsed;
        }
      } else {
        debtId = _debtId;
      }
    }
    final int? accountId = _showAccount ? _accountId : null;
    if (_isExpense && accountId != null) {
      // El formulario se cierra antes de llamar al backend: avisar acá evita
      // perder lo escrito por un rechazo de saldo insuficiente.
      final Iterable<Account> selected =
          (ref.read(accountsProvider).valueOrNull ?? const <Account>[])
              .where((Account a) => a.id == accountId);
      if (selected.isNotEmpty && amount > selected.first.currentBalance) {
        setState(() => _error = 'Saldo insuficiente: ${selected.first.name} '
            'tiene ${AppFormatters.currency(selected.first.currentBalance)}.');
        return;
      }
    }
    final MovementDraft draft = MovementDraft(
      amount: amount,
      date: _locked ? initial!.date : _date,
      description: _description.text.trim().isEmpty
          ? null
          : _description.text.trim(),
      categoryId: _categoryId,
      paymentMethod: _isExpense
          ? (_locked ? initial!.paymentMethod : _paymentMethod)
          : null,
      cardId: cardId,
      installmentCount: installmentCount,
      debtId: debtId,
      accountId: accountId,
    );
    // Breve confirmación visual (check animado) antes de cerrar el sheet.
    setState(() => _confirming = true);
    await Future<void>.delayed(const Duration(milliseconds: 220));
    if (!mounted) return;
    Navigator.of(context).pop((type: _type, draft: draft));
  }

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    // Gasto en rojo, ingreso en esmeralda: el monto y el botón heredan el tono.
    final Color accent = _isExpense ? koro.danger : koro.success;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.lg + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.initial != null
                    ? (_isExpense ? 'Editar gasto' : 'Editar ingreso')
                    : (_isExpense ? 'Nuevo gasto' : 'Nuevo ingreso'),
                style: AppTextStyles.titleLarge(koro.foreground),
              ),
              if (widget.allowTypeToggle) ...[
                const SizedBox(height: AppSpacing.md),
                SegmentedButton<MovementType>(
                  segments: const [
                    ButtonSegment(
                        value: MovementType.income, label: Text('Ingreso')),
                    ButtonSegment(
                        value: MovementType.expense, label: Text('Gasto')),
                  ],
                  selected: {_type},
                  onSelectionChanged: (s) => setState(() {
                    _type = s.first;
                    _categoryId = null;
                    _categoryName = null;
                  }),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              Center(
                child: TextField(
                  controller: _amount,
                  enabled: !_locked,
                  keyboardType:
              const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: const [AmountInputFormatter()],
                  textAlign: TextAlign.center,
                  style: AppTextStyles.numericLarge(accent),
                  decoration: const InputDecoration(
                    hintText: r'$ 0',
                    border: InputBorder.none,
                    filled: false,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              TextField(
                controller: _description,
                textCapitalization: TextCapitalization.sentences,
                decoration:
                    const InputDecoration(labelText: 'Descripción (opcional)'),
              ),
              const SizedBox(height: AppSpacing.md),
              InkWell(
                borderRadius: BorderRadius.circular(AppRadii.md),
                onTap: _pickCategory,
                child: InputDecorator(
                  decoration: const InputDecoration(labelText: 'Categoría'),
                  child: Row(
                    children: [
                      Icon(CategoryVisuals.iconForName(_categoryName),
                          size: 18,
                          color: CategoryVisuals.colorForName(_categoryName,
                              income: !_isExpense)),
                      const SizedBox(width: AppSpacing.sm),
                      Text(_categoryName ?? 'Sin categoría',
                          style: AppTextStyles.bodyLarge(koro.foreground)),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Sugerir con IA',
                        visualDensity: VisualDensity.compact,
                        onPressed: _suggesting ? null : _suggestCategory,
                        icon: _suggesting
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2))
                            : const Icon(Icons.auto_awesome, size: 18),
                      ),
                      const Icon(Icons.chevron_right_rounded, size: 18),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              InkWell(
                borderRadius: BorderRadius.circular(AppRadii.md),
                onTap: _locked ? null : _pickDate,
                child: InputDecorator(
                  decoration: InputDecoration(
                      labelText: 'Fecha', enabled: !_locked),
                  child: Row(
                    children: [
                      const Icon(Icons.calendar_today_outlined, size: 16),
                      const SizedBox(width: AppSpacing.sm),
                      Text(AppFormatters.longDate(_date),
                          style: AppTextStyles.bodyLarge(koro.foreground)),
                    ],
                  ),
                ),
              ),
              if (_isExpense) ...[
                const SizedBox(height: AppSpacing.md),
                InputDecorator(
                  decoration: InputDecoration(
                      labelText: 'Método de pago', enabled: !_locked),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<PaymentMethod>(
                      isDense: true,
                      isExpanded: true,
                      value: _paymentMethod,
                      items: [
                        for (final PaymentMethod m in PaymentMethod.values)
                          DropdownMenuItem(value: m, child: Text(m.label)),
                      ],
                      onChanged: _locked ? null : _changePaymentMethod,
                    ),
                  ),
                ),
                if (_showLinks)
                  ExpenseLinkFields(
                    isCredit: _isCredit,
                    cardId: _cardId,
                    debtId: _debtId,
                    installments: _installments,
                    onCardChanged: (id) => setState(() => _cardId = id),
                    onDebtChanged: (id) => setState(() {
                      _debtId = id;
                      // Un gasto se enlaza a una deuda o a una cuenta, no a
                      // ambas.
                      if (id != null) _accountId = null;
                    }),
                  ),
              ],
              if (_showAccount)
                AccountLinkField(
                  label: _isExpense ? 'Desde la cuenta' : 'A la cuenta',
                  accountId: _accountId,
                  onChanged: (id) => setState(() {
                    _accountId = id;
                    if (id != null) _debtId = null;
                  }),
                ),
              if (_locked) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  widget.initial!.isLinkedToAccount
                      ? 'Está ligado a una cuenta. Para cambiar el monto o la '
                          'fecha, anúlalo (deslízalo en Movimientos) y '
                          'regístralo de nuevo'
                      : 'Está ligado a una deuda/tarjeta. Para cambiar el '
                          'monto o la fecha, anúlalo (deslízalo en '
                          'Movimientos) y regístralo de nuevo',
                  style: AppTextStyles.bodyMedium(koro.mutedForeground),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: AppSpacing.md),
                Text(_error!, style: AppTextStyles.bodyMedium(koro.danger)),
              ],
              const SizedBox(height: AppSpacing.lg),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: koro.onAccent,
                  disabledBackgroundColor: accent.withValues(alpha: 0.35),
                ),
                onPressed: _confirming ? null : _submit,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  switchInCurve: Curves.easeOut,
                  child: _confirming
                      ? const Icon(Icons.check_rounded, key: ValueKey('check'))
                          .animate()
                          .scale(
                            begin: const Offset(0.6, 0.6),
                            end: const Offset(1, 1),
                            duration: 180.ms,
                            curve: Curves.easeOut,
                          )
                      : const Text('Guardar', key: ValueKey('label')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

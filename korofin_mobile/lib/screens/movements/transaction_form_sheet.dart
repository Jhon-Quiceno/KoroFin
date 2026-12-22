import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../data/category_visuals.dart';
import '../../core/format/amount_input_formatter.dart';
import '../../data/formatters.dart';
import '../../models/ai.dart';
import '../../models/category.dart';
import '../../models/movement.dart';
import '../../state/ai/ai_controller.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';
import '../categories/category_picker_sheet.dart';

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
}) {
  return showModalBottomSheet<MovementFormResult>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _TransactionFormSheet(
      type: type,
      initial: initial,
      allowTypeToggle: allowTypeToggle,
    ),
  );
}

class _TransactionFormSheet extends ConsumerStatefulWidget {
  const _TransactionFormSheet({
    required this.type,
    required this.allowTypeToggle,
    this.initial,
  });

  final MovementType type;
  final Movement? initial;
  final bool allowTypeToggle;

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

  int? _categoryId;
  String? _categoryName;
  String? _error;
  bool _suggesting = false;
  bool _confirming = false;

  bool get _isExpense => _type == MovementType.expense;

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
  }

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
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
    final double? amount = _parsedAmount;
    if (amount == null) {
      setState(() => _error = 'Ingresá un monto válido mayor a cero.');
      return;
    }
    final MovementDraft draft = MovementDraft(
      amount: amount,
      date: _date,
      description: _description.text.trim().isEmpty
          ? null
          : _description.text.trim(),
      categoryId: _categoryId,
      paymentMethod: _isExpense ? _paymentMethod : null,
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
                onTap: _pickDate,
                child: InputDecorator(
                  decoration: const InputDecoration(labelText: 'Fecha'),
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
                  decoration:
                      const InputDecoration(labelText: 'Método de pago'),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<PaymentMethod>(
                      isDense: true,
                      isExpanded: true,
                      value: _paymentMethod,
                      items: [
                        for (final PaymentMethod m in PaymentMethod.values)
                          DropdownMenuItem(value: m, child: Text(m.label)),
                      ],
                      onChanged: (m) =>
                          setState(() => _paymentMethod = m ?? _paymentMethod),
                    ),
                  ),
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

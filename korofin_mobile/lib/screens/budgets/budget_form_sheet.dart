import 'package:flutter/material.dart';

import '../../core/format/amount_input_formatter.dart';
import '../../data/category_visuals.dart';
import '../../models/budget.dart';
import '../../models/category.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';
import '../categories/category_picker_sheet.dart';
import '../debts_hub/hub_widgets.dart';

/// `amount == null` significa quitar el presupuesto.
typedef BudgetFormData = ({int categoryId, double? amount});

/// Modal para crear un presupuesto o, con [initial], cambiarlo o quitarlo.
Future<BudgetFormData?> showBudgetForm(BuildContext context,
        {Budget? initial}) =>
    showModalBottomSheet<BudgetFormData>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      clipBehavior: Clip.antiAlias,
      shape: hubSheetShape,
      builder: (context) => _BudgetFormSheet(initial: initial),
    );

class _BudgetFormSheet extends StatefulWidget {
  const _BudgetFormSheet({this.initial});

  final Budget? initial;

  @override
  State<_BudgetFormSheet> createState() => _BudgetFormSheetState();
}

class _BudgetFormSheetState extends State<_BudgetFormSheet> {
  late int? _categoryId = widget.initial?.categoryId;
  late String? _categoryName = widget.initial?.categoryName;
  late final TextEditingController _amount = TextEditingController(
      text: widget.initial == null
          ? ''
          : amountFieldText(widget.initial!.monthlyAmount));
  String? _error;

  bool get _isEdit => widget.initial != null;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _pickCategory() async {
    final Category? picked =
        await showCategoryPicker(context, kind: CategoryKind.expense);
    if (picked == null || !mounted) return;
    setState(() {
      _categoryId = picked.id;
      _categoryName = picked.name;
    });
  }

  void _submit() {
    final int? categoryId = _categoryId;
    final double amount = parseFormattedAmount(_amount.text) ?? 0;
    if (categoryId == null) {
      setState(() => _error = 'Elige una categoría.');
      return;
    }
    if (amount <= 0) {
      setState(() => _error = 'Escribe un monto mayor a cero.');
      return;
    }
    Navigator.of(context).pop((categoryId: categoryId, amount: amount));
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
                Text(_isEdit ? 'Editar presupuesto' : 'Nuevo presupuesto',
                    style: AppTextStyles.titleLarge(koro.foreground)),
                const SizedBox(height: AppSpacing.xs),
                Text('Se repite cada mes. Te avisamos al 80 % y al 100 %.',
                    style: AppTextStyles.bodyMedium(koro.mutedForeground)),
                const SizedBox(height: AppSpacing.lg),
                InkWell(
                  borderRadius: BorderRadius.circular(AppRadii.md),
                  onTap: _isEdit ? null : _pickCategory,
                  child: InputDecorator(
                    decoration: InputDecoration(
                        labelText: 'Categoría', enabled: !_isEdit),
                    child: Row(
                      children: [
                        Icon(CategoryVisuals.iconForName(_categoryName),
                            size: 18,
                            color: CategoryVisuals.colorForName(_categoryName)),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(_categoryName ?? 'Elige una categoría',
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.bodyLarge(koro.foreground)),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _amount,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: const [AmountInputFormatter()],
                  decoration: const InputDecoration(labelText: 'Tope mensual'),
                ),
                if (_error != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  Text(_error!, style: AppTextStyles.bodyMedium(koro.danger)),
                ],
                const SizedBox(height: AppSpacing.lg),
                ElevatedButton(
                    onPressed: _submit,
                    child: const Text('Guardar presupuesto')),
                if (_isEdit)
                  Center(
                    child: TextButton(
                      style: TextButton.styleFrom(foregroundColor: koro.danger),
                      onPressed: () => Navigator.of(context)
                          .pop((categoryId: _categoryId!, amount: null)),
                      child: const Text('Quitar presupuesto'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

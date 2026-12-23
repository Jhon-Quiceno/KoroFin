import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/formatters.dart';
import '../../models/credit_card.dart';
import '../../models/debt.dart';
import '../../state/cards/cards_controller.dart';
import '../../state/debts/debts_controller.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';

/// Campos del formulario de gasto que enlazan el gasto con una tarjeta de
/// crédito (con cuotas opcionales) o con una deuda. Son excluyentes: con medio
/// de pago crédito solo se ofrece la tarjeta; con cualquier otro, solo la deuda.
class ExpenseLinkFields extends ConsumerWidget {
  const ExpenseLinkFields({
    super.key,
    required this.isCredit,
    required this.cardId,
    required this.debtId,
    required this.installments,
    required this.onCardChanged,
    required this.onDebtChanged,
  });

  final bool isCredit;
  final int? cardId;
  final int? debtId;
  final TextEditingController installments;
  final ValueChanged<int?> onCardChanged;
  final ValueChanged<int?> onDebtChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return isCredit ? _cardFields(context, ref) : _debtField(context, ref);
  }

  Widget _cardFields(BuildContext context, WidgetRef ref) {
    final koro = context.koroColors;
    final AsyncValue<List<CreditCard>> cards = ref.watch(cardsProvider);

    return cards.when(
      loading: () => const Padding(
        padding: EdgeInsets.only(top: AppSpacing.md),
        child: LinearProgressIndicator(),
      ),
      error: (_, _) => Padding(
        padding: const EdgeInsets.only(top: AppSpacing.md),
        child: Text('No se pudieron cargar tus tarjetas.',
            style: AppTextStyles.bodyMedium(koro.danger)),
      ),
      data: (List<CreditCard> list) {
        if (list.isEmpty) {
          return Padding(
            padding: const EdgeInsets.only(top: AppSpacing.md),
            child: Text('Registra una tarjeta en Deudas y tarjetas',
                style: AppTextStyles.bodyMedium(koro.mutedForeground)),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: AppSpacing.md),
            InputDecorator(
              decoration: const InputDecoration(labelText: 'Tarjeta'),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  isDense: true,
                  isExpanded: true,
                  value: list.any((c) => c.id == cardId) ? cardId : null,
                  hint: const Text('Elegí una tarjeta'),
                  items: [
                    for (final CreditCard c in list)
                      DropdownMenuItem(
                        value: c.id,
                        child: Text(c.name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: onCardChanged,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: installments,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Cuotas (opcional)',
                helperText: 'Vacío = pago en una sola cuota',
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _debtField(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<Debt>> debts = ref.watch(debtsProvider);
    // Si no hay deudas con saldo (o no cargaron), el selector simplemente no
    // aparece: es opcional y no debe estorbar el flujo normal del gasto.
    final List<Debt> open = (debts.valueOrNull ?? const <Debt>[])
        .where((Debt d) => d.remainingAmount > 0)
        .toList(growable: false);
    if (open.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: InputDecorator(
        decoration: const InputDecoration(labelText: 'Aplicar a deuda'),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<int?>(
            isDense: true,
            isExpanded: true,
            value: open.any((d) => d.id == debtId) ? debtId : null,
            items: [
              const DropdownMenuItem<int?>(
                  value: null, child: Text('Ninguna')),
              for (final Debt d in open)
                DropdownMenuItem<int?>(
                  value: d.id,
                  child: Text(
                    '${d.name} · ${AppFormatters.currency(d.remainingAmount)}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: onDebtChanged,
          ),
        ),
      ),
    );
  }
}

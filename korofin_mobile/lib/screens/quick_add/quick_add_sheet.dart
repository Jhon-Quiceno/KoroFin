import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_exception.dart';
import '../../models/movement.dart';
import '../../state/movements/movements_controller.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';
import '../../widgets/cards/glass_card.dart';
import '../movements/transaction_form_sheet.dart';

/// Pantalla 17 — Quick Add: alta rápida desde el FAB de cualquier pantalla
/// principal. Primero deja elegir entre cargar el movimiento a mano o
/// escanear un recibo; "a mano" reusa el formulario compartido con el toggle
/// Ingreso/Gasto y persiste el movimiento contra el backend, "escanear"
/// navega a la pantalla de escaneo (que ya tiene su propio flujo de guardado).
Future<void> showQuickAddSheet(BuildContext context, WidgetRef ref) async {
  final _QuickAddOption? option = await showModalBottomSheet<_QuickAddOption>(
    context: context,
    showDragHandle: true,
    builder: (_) => const _QuickAddOptionsSheet(),
  );
  if (option == null || !context.mounted) return;

  switch (option) {
    case _QuickAddOption.manual:
      await _addManually(context, ref);
    case _QuickAddOption.scanReceipt:
      context.push('/receipt-scan');
  }
}

Future<void> _addManually(BuildContext context, WidgetRef ref) async {
  final MovementFormResult? result = await showTransactionForm(
    context,
    type: MovementType.expense,
    allowTypeToggle: true,
  );
  if (result == null) return;
  try {
    final AddOutcome outcome =
        await ref.read(movementsProvider(result.type).notifier).add(result.draft);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(outcome == AddOutcome.queued
            ? 'Sin conexión: se guardó en el dispositivo y se sincronizará automáticamente.'
            : 'Movimiento guardado'),
      ));
    }
  } on ApiException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }
}

enum _QuickAddOption { manual, scanReceipt }

/// Sheet chico con las dos formas de registrar un movimiento desde el FAB.
class _QuickAddOptionsSheet extends StatelessWidget {
  const _QuickAddOptionsSheet();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Agregar movimiento',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: AppSpacing.lg),
            _QuickAddOptionTile(
              icon: Icons.edit_outlined,
              label: 'Agregar manualmente',
              onTap: () =>
                  Navigator.of(context).pop(_QuickAddOption.manual),
            ),
            const SizedBox(height: AppSpacing.sm),
            _QuickAddOptionTile(
              icon: Icons.document_scanner_outlined,
              label: 'Escanear recibo',
              onTap: () =>
                  Navigator.of(context).pop(_QuickAddOption.scanReceipt),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickAddOptionTile extends StatelessWidget {
  const _QuickAddOptionTile(
      {required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg, vertical: AppSpacing.md),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: koro.foreground.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 20, color: koro.foreground),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(label, style: AppTextStyles.titleMedium(koro.foreground)),
          ),
          Icon(Icons.chevron_right_rounded, color: koro.mutedForeground),
        ],
      ),
    );
  }
}

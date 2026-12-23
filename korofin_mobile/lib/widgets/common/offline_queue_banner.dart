import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/offline_queue/offline_queue_controller.dart';
import '../../state/offline_queue/offline_queue_state.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';
import '../cards/glass_card.dart';

/// Aviso de movimientos creados sin conexión que todavía no se sincronizaron.
/// Se oculta por completo cuando no hay pendientes; mientras sincroniza
/// muestra un spinner en vez del botón manual.
class OfflineQueueBanner extends ConsumerWidget {
  const OfflineQueueBanner({super.key});

  Future<void> _discard(BuildContext context, WidgetRef ref) async {
    final bool ok = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('¿Descartar los pendientes?'),
            content: const Text(
                'Hazlo si ya aparecen en Movimientos o si no los necesitas. '
                'Los que no se hayan guardado se perderán.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Cancelar')),
              FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Descartar')),
            ],
          ),
        ) ??
        false;
    if (!ok) return;
    await ref.read(offlineQueueControllerProvider.notifier).discardRetained();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final OfflineQueueState state = ref.watch(offlineQueueControllerProvider);
    final bool hasDiscarded = state.lastDiscardedCount > 0;
    final bool hasFailed = state.failedCount > 0;
    if (!state.hasPending && !hasDiscarded) return const SizedBox.shrink();

    final koro = context.koroColors;
    final String message = state.syncing
        ? 'Sincronizando ${state.pendingCount} movimiento(s)...'
        : hasFailed
            ? '${state.failedCount} gasto(s) no se pudieron registrar: '
                '${state.failureMessage ?? 'el servidor los rechazó'}. '
                'Corregí lo necesario y tocá Sincronizar para reintentar.'
        : hasDiscarded
            ? '${state.lastDiscardedCount} movimiento(s) no se pudieron '
                'sincronizar y se perdieron. Volvé a registrarlos.'
            : state.heldForConfirmationCount > 0
                ? '${state.heldForConfirmationCount} movimiento(s) necesitan '
                    'tu confirmación para reintentar (puede que ya se hayan '
                    'registrado).'
                : '${state.pendingCount} movimiento(s) sin sincronizar';

    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.md),
      child: GlassCard(
        radius: AppRadii.md,
        accentColor: koro.warning,
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
        child: Row(
          children: [
            Icon(Icons.cloud_off_outlined, size: 18, color: koro.warning),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    message,
                    style: AppTextStyles.labelSmall(koro.foreground),
                  ),
                  if (state.hasRetained && !state.syncing)
                    TextButton(
                      style: TextButton.styleFrom(padding: EdgeInsets.zero),
                      onPressed: () => _discard(context, ref),
                      child: const Text('Descartar'),
                    ),
                ],
              ),
            ),
            if (state.syncing)
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else if (state.hasPending)
              TextButton(
                onPressed: () =>
                    ref.read(offlineQueueControllerProvider.notifier).syncNow(),
                child: const Text('Sincronizar'),
              ),
          ],
        ),
      ),
    );
  }
}

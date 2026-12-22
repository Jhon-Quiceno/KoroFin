import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/nequi_capture/nequi_capture_controller.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';
import '../../widgets/cards/glass_card.dart';
import '../../widgets/common/app_badge.dart';

/// Pantalla de permisos de la captura automática de pagos (Nequi). Android no
/// permite concederlos con un diálogo: cada uno se activa a mano en una
/// pantalla de Ajustes distinta, así que cada fila abre la suya y se vuelve a
/// leer su estado al regresar a la app.
///
/// - Acceso a notificaciones: obligatorio, sin él no se lee nada.
/// - Mostrar sobre otras apps: permite que el formulario se abra solo desde
///   segundo plano (Android 10+ lo bloquea sin este permiso).
/// - Batería sin restricciones: evita que el sistema mate o desvincule el
///   listener y se pierdan pagos.
///
/// En Android 13+ las apps instaladas por APK (fuera de Play Store) tienen el
/// acceso a notificaciones bloqueado como "ajuste restringido". Ningún código
/// puede saltarlo: el usuario debe habilitar "Permitir ajustes restringidos"
/// desde "Información de la app"; mientras no esté concedido se muestran esos
/// pasos.
class NequiCapturePermissionScreen extends ConsumerStatefulWidget {
  const NequiCapturePermissionScreen({super.key});

  @override
  ConsumerState<NequiCapturePermissionScreen> createState() =>
      _NequiCapturePermissionScreenState();
}

class _NequiCapturePermissionScreenState
    extends ConsumerState<NequiCapturePermissionScreen> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Al volver de Ajustes del sistema se vuelve a leer el estado, para que los
  /// badges reflejen el cambio sin tener que tirar para refrescar.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  void _refresh() {
    ref.invalidate(nequiPermissionStatusProvider);
    ref.invalidate(nequiOverlayStatusProvider);
    ref.invalidate(nequiBatteryStatusProvider);
  }

  NequiCaptureController get _controller =>
      ref.read(nequiCaptureControllerProvider.notifier);

  Future<void> _openListenerSettings() async {
    await _controller.requestPermission();
    ref.invalidate(nequiPermissionStatusProvider);
  }

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    final bool listenerGranted =
        ref.watch(nequiPermissionStatusProvider).valueOrNull ?? false;

    return Scaffold(
      appBar: AppBar(title: const Text('Captura de pagos (Nequi)')),
      body: RefreshIndicator(
        onRefresh: () async => _refresh(),
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            Text(
              'Cuando llegue una notificación de Nequi de un pago, envío o '
              'recibo de plata, KoroFin abre el formulario de "Agregar '
              'movimiento" ya lleno para que lo confirmes. Nunca se crea el '
              'movimiento sin que lo confirmes vos.',
              style: AppTextStyles.bodyMedium(koro.mutedForeground),
            ),
            const SizedBox(height: AppSpacing.lg),
            _PermissionTile(
              icon: Icons.notifications_active_outlined,
              title: 'Acceso a notificaciones',
              description: 'Necesario para leer los avisos de Nequi. Buscá '
                  '"KoroFin" en la lista y activalo.',
              status: ref.watch(nequiPermissionStatusProvider),
              actionLabel:
                  listenerGranted ? 'Abrir ajustes' : 'Activar acceso',
              onAction: _openListenerSettings,
            ),
            const SizedBox(height: AppSpacing.md),
            _PermissionTile(
              icon: Icons.layers_outlined,
              title: 'Mostrar sobre otras apps',
              description: 'Permite que el formulario se abra solo, sin que '
                  'tengas que tocar nada, aunque estés en otra app. Sin esto '
                  'recibís un aviso para tocar.',
              status: ref.watch(nequiOverlayStatusProvider),
              actionLabel: 'Abrir ajustes',
              onAction: _controller.requestOverlayPermission,
            ),
            const SizedBox(height: AppSpacing.md),
            _PermissionTile(
              icon: Icons.battery_charging_full_outlined,
              title: 'Batería sin restricciones',
              description: 'Evita que el sistema cierre el servicio que lee '
                  'las notificaciones. En la lista, buscá KoroFin y elegí '
                  '"No optimizar".',
              status: ref.watch(nequiBatteryStatusProvider),
              actionLabel: 'Abrir ajustes',
              onAction: _controller.openBatterySettings,
            ),
            if (!listenerGranted) ...[
              const SizedBox(height: AppSpacing.lg),
              _RestrictedSettingsHelp(onOpenAppDetails: _controller.openAppDetails),
            ],
          ],
        ),
      ),
    );
  }
}

/// Fila de un permiso: qué es, su estado actual y el botón que abre su
/// pantalla de Ajustes.
class _PermissionTile extends StatelessWidget {
  const _PermissionTile({
    required this.icon,
    required this.title,
    required this.description,
    required this.status,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String description;
  final AsyncValue<bool> status;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: koro.mutedForeground),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(title, style: AppTextStyles.titleMedium(koro.foreground)),
              ),
              status.when(
                loading: () => const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                error: (_, _) => AppBadge(
                  label: 'Sin verificar',
                  color: koro.mutedForeground,
                  icon: Icons.error_outline,
                ),
                data: (granted) => AppBadge(
                  label: granted ? 'Activado' : 'Desactivado',
                  color: granted ? koro.success : koro.mutedForeground,
                  icon: granted ? Icons.check_circle_outline : Icons.block_outlined,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(description, style: AppTextStyles.bodyMedium(koro.mutedForeground)),
          const SizedBox(height: AppSpacing.md),
          OutlinedButton.icon(
            onPressed: onAction,
            icon: const Icon(Icons.settings_outlined),
            label: Text(actionLabel),
          ),
        ],
      ),
    );
  }
}

/// Pasos para desbloquear el "ajuste restringido" de Android 13+.
class _RestrictedSettingsHelp extends StatelessWidget {
  const _RestrictedSettingsHelp({required this.onOpenAppDetails});

  final VoidCallback onOpenAppDetails;

  static const List<String> _steps = [
    'Tocá "Abrir información de la app".',
    'Arriba a la derecha, tocá el menú ⋮ y elegí "Permitir ajustes restringidos" '
        '(confirmá con tu PIN o huella).',
    'Volvé acá y tocá "Activar acceso": el interruptor de KoroFin ya se podrá activar.',
  ];

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    return GlassCard(
      accentColor: koro.warning,
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.xxl, AppSpacing.lg, AppSpacing.lg, AppSpacing.lg),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('¿El interruptor aparece bloqueado?', style: AppTextStyles.titleMedium(koro.foreground)),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'En Android 13 o superior, si instalaste KoroFin desde un APK, el '
              'sistema marca este acceso como "Ajuste restringido". Para '
              'desbloquearlo:',
              style: AppTextStyles.bodyMedium(koro.mutedForeground),
            ),
            const SizedBox(height: AppSpacing.md),
            for (int i = 0; i < _steps.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Text('${i + 1}. ${_steps[i]}', style: AppTextStyles.bodyMedium(koro.foreground)),
              ),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              onPressed: onOpenAppDetails,
              icon: const Icon(Icons.info_outline),
              label: const Text('Abrir información de la app'),
            ),
          ],
      ),
    );
  }
}

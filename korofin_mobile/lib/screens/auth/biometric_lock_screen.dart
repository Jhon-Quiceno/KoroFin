import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/auth/auth_controller.dart';
import '../../state/lock/lock_controller.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';
import '../../widgets/cards/glass_card.dart';

/// Screen 18 — Bloqueo biométrico: lock screen con Face ID/huella. Sin PIN de
/// respaldo: si la biometría falla o no responde, la única salida es cerrar
/// sesión (vuelve al login con correo y contraseña).
///
/// No navega directamente: el `redirect` de `app_router.dart` observa
/// [AppLockState] y saca a la app de esta pantalla en cuanto el desbloqueo
/// biométrico tiene éxito, devolviendo al destino original.
class BiometricLockScreen extends ConsumerStatefulWidget {
  const BiometricLockScreen({super.key});

  @override
  ConsumerState<BiometricLockScreen> createState() =>
      _BiometricLockScreenState();
}

class _BiometricLockScreenState extends ConsumerState<BiometricLockScreen> {
  bool _checking = true;
  bool _authenticating = false;
  bool _loggingOut = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryBiometric());
  }

  /// Si el desbloqueo tiene éxito, el redirect del router saca de esta
  /// pantalla solo; si no, se queda acá mostrando el botón para reintentar.
  Future<void> _tryBiometric() async {
    setState(() => _checking = true);
    await ref.read(lockControllerProvider.notifier).unlockWithBiometrics();
    if (!mounted) return;
    setState(() {
      _checking = false;
      _authenticating = false;
    });
  }

  Future<void> _retry() async {
    setState(() => _authenticating = true);
    await _tryBiometric();
  }

  Future<void> _logout() async {
    setState(() => _loggingOut = true);
    await ref.read(authControllerProvider.notifier).logout();
  }

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    return Scaffold(
      backgroundColor: koro.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: Column(
            children: [
              const Spacer(),
              GlassCard(
                strong: true,
                radius: AppRadii.xl,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xxl,
                  vertical: AppSpacing.xxxl,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        color: koro.accent.withValues(alpha: 0.10),
                        shape: BoxShape.circle,
                        border: Border.all(color: koro.borderStrong),
                      ),
                      child: Icon(
                        Icons.fingerprint,
                        size: 44,
                        color: koro.accent,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxl),
                    Text(
                      'Toca para desbloquear KoroFin',
                      style: AppTextStyles.titleLarge(koro.foreground),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'Usa Face ID o tu huella para continuar',
                      style: AppTextStyles.bodyMedium(koro.mutedForeground),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.xxxl),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _checking || _authenticating ? null : _retry,
                        icon: const Icon(Icons.fingerprint),
                        label: const Text('Desbloquear'),
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: _loggingOut ? null : _logout,
                child: Text(
                  'Cerrar sesión',
                  style: AppTextStyles.labelMedium(koro.mutedForeground),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

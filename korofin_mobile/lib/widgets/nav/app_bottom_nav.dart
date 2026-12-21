import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';

/// Destino de la barra inferior.
class AppNavDestination {
  const AppNavDestination({
    required this.icon,
    required this.activeIcon,
    required this.label,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
}

/// Barra inferior de vidrio con desenfoque: el ítem activo lleva un indicador
/// en píldora. Por defecto muestra los 4 destinos de las ramas actuales del
/// router ([fourDestinations]); [fiveDestinations] es la variante del diseño
/// (Dashboard, Gastos, Ingresos, Deudas, IA) para cuando el router tenga 5
/// ramas.
class AppBottomNav extends StatelessWidget {
  const AppBottomNav({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.destinations = fourDestinations,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<AppNavDestination> destinations;

  static const List<AppNavDestination> fourDestinations = <AppNavDestination>[
    AppNavDestination(
        icon: Icons.home_outlined, activeIcon: Icons.home_rounded, label: 'Inicio'),
    AppNavDestination(
        icon: Icons.swap_horiz_outlined,
        activeIcon: Icons.swap_horiz_rounded,
        label: 'Movimientos'),
    AppNavDestination(
        icon: Icons.account_balance_wallet_outlined,
        activeIcon: Icons.account_balance_wallet,
        label: 'Deudas'),
    AppNavDestination(
        icon: Icons.smart_toy_outlined,
        activeIcon: Icons.smart_toy,
        label: 'Asistente'),
  ];

  static const List<AppNavDestination> fiveDestinations = <AppNavDestination>[
    AppNavDestination(
        icon: Icons.dashboard_outlined,
        activeIcon: Icons.dashboard_rounded,
        label: 'Dashboard'),
    AppNavDestination(
        icon: Icons.south_west_rounded,
        activeIcon: Icons.south_west_rounded,
        label: 'Gastos'),
    AppNavDestination(
        icon: Icons.north_east_rounded,
        activeIcon: Icons.north_east_rounded,
        label: 'Ingresos'),
    AppNavDestination(
        icon: Icons.account_balance_wallet_outlined,
        activeIcon: Icons.account_balance_wallet,
        label: 'Deudas'),
    AppNavDestination(
        icon: Icons.auto_awesome_outlined,
        activeIcon: Icons.auto_awesome,
        label: 'IA'),
  ];

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: koro.background.withValues(alpha: 0.72),
            border: Border(top: BorderSide(color: koro.glassBorderTop)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm, vertical: AppSpacing.sm),
              child: Row(
                children: [
                  for (int i = 0; i < destinations.length; i++)
                    Expanded(
                      child: _NavItem(
                        destination: destinations[i],
                        selected: i == currentIndex,
                        onTap: () => onTap(i),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final AppNavDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    final Color color = selected ? koro.foreground : koro.mutedForeground;
    return Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                width: 56,
                height: 30,
                decoration: BoxDecoration(
                  color: selected
                      ? koro.foreground.withValues(alpha: 0.12)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                ),
                child: Icon(
                  selected ? destination.activeIcon : destination.icon,
                  size: 22,
                  color: color,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                destination.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption(color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

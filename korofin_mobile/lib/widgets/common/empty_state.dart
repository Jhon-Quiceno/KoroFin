import 'package:flutter/material.dart';

import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';

/// Estado vacío genérico: ícono, título, descripción y un contenido opcional
/// (p. ej. chips de sugerencias del Asistente IA).
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.child,
  });

  final IconData icon;
  final String title;
  final String description;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: koro.glassFill,
                shape: BoxShape.circle,
                border: Border.all(color: koro.glassBorderTop),
              ),
              child: Icon(icon, size: 28, color: koro.mutedForeground),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(title,
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center),
            const SizedBox(height: AppSpacing.sm),
            Text(
              description,
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            if (child != null) ...[
              const SizedBox(height: AppSpacing.xl),
              child!,
            ],
          ],
        ),
      ),
    );
  }
}

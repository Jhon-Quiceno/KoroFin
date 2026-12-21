import 'package:flutter/material.dart';

import '../../data/formatters.dart';
import '../../models/notification.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';

/// Fila de notificación con ícono por tipo y realce sutil mientras no está
/// leída. Deslizar de derecha a izquierda la marca como leída.
class NotificationTile extends StatelessWidget {
  const NotificationTile(
      {super.key, required this.notification, required this.onRead});

  final AppNotification notification;
  final VoidCallback onRead;

  Color _color(KoroFinColors koro) {
    switch (notification.kind) {
      case NotificationKind.overspendAlert:
      case NotificationKind.paymentReminder:
      case NotificationKind.cardCycleClose:
        return koro.warning;
      case NotificationKind.monthEndPrediction:
      case NotificationKind.weeklySummary:
        return koro.info;
      case NotificationKind.inactivityReminder:
      case NotificationKind.system:
        return AppColors.categoryPalette[5];
    }
  }

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    final ThemeData theme = Theme.of(context);
    final Color color = _color(koro);

    return Dismissible(
      key: ValueKey<int>(notification.id),
      direction: notification.read
          ? DismissDirection.none
          : DismissDirection.endToStart,
      confirmDismiss: (_) async {
        onRead();
        return false;
      },
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        color: koro.success.withValues(alpha: 0.15),
        child: Icon(Icons.done_rounded, color: koro.success),
      ),
      child: Container(
        color: notification.read
            ? Colors.transparent
            : koro.glassFill,
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg, vertical: AppSpacing.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  shape: BoxShape.circle),
              child: Icon(notification.kind.icon, size: 18, color: color),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(notification.title, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(notification.message, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: AppSpacing.xs),
                  Text(AppFormatters.relative(notification.createdAt),
                      style: AppTextStyles.caption(koro.mutedForeground)),
                ],
              ),
            ),
            if (!notification.read)
              Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(top: AppSpacing.xs),
                decoration: BoxDecoration(
                  color: koro.accent,
                  shape: BoxShape.circle,
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                        color: koro.accent.withValues(alpha: 0.5),
                        blurRadius: 6),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

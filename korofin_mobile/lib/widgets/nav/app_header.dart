import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/auth/auth_controller.dart';
import '../../state/notifications/notifications_controller.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';

/// Barra superior compartida: título/subtítulo a la izquierda y dos íconos
/// persistentes (campana con badge de no leídas, avatar con la inicial real)
/// que abren Notificaciones y Configuración (el avatar también lleva ahí).
class AppHeader extends ConsumerWidget implements PreferredSizeWidget {
  const AppHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onNotificationsTap,
    this.onProfileTap,
    this.leading,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onNotificationsTap;
  final VoidCallback? onProfileTap;
  final Widget? leading;

  @override
  Size get preferredSize => const Size.fromHeight(76);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final koro = context.koroColors;
    final int unread =
        ref.watch(unreadCountProvider).maybeWhen(data: (n) => n, orElse: () => 0);
    final String initial = ref
        .watch(authControllerProvider.select((s) => s.user?.name ?? ''))
        .trim()
        .split(' ')
        .where((p) => p.isNotEmpty)
        .map((p) => p[0].toUpperCase())
        .take(1)
        .join();

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 12, 4),
        child: Row(
          children: [
            if (leading != null)
              Padding(
                  padding: const EdgeInsets.only(right: 12), child: leading),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineMedium),
                  if (subtitle != null)
                    Text(subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium),
                ],
              ),
            ),
            Stack(
              clipBehavior: Clip.none,
              children: [
                _HeaderIconButton(
                  icon: Icons.notifications_outlined,
                  tooltip: 'Notificaciones',
                  onTap: onNotificationsTap,
                ),
                if (unread > 0)
                  Positioned(
                    right: 2,
                    top: 2,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      constraints:
                          const BoxConstraints(minWidth: 16, minHeight: 16),
                      decoration: BoxDecoration(
                        color: koro.accent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        unread > 9 ? '9+' : '$unread',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: koro.onAccent,
                            fontSize: 9,
                            fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 4),
            InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: onProfileTap,
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: CircleAvatar(
                  radius: 19,
                  backgroundColor: koro.accent,
                  child: Text(initial.isEmpty ? '?' : initial,
                      style: AppTextStyles.labelMedium(koro.onAccent)
                          .copyWith(fontWeight: FontWeight.w700)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton(
      {required this.icon, required this.tooltip, this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      icon: Icon(icon, size: 22, color: koro.foreground),
      style: IconButton.styleFrom(
        backgroundColor: koro.glassFill,
        shape: CircleBorder(side: BorderSide(color: koro.glassBorderTop)),
        minimumSize: const Size(48, 48),
      ),
    );
  }
}

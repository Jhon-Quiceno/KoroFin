import 'package:flutter/material.dart';

/// Texto del aviso según cuántos movimientos quedarían sin sincronizar.
String logoutPendingMessage(int pending) => pending == 1
    ? 'Tienes 1 movimiento sin sincronizar. Si cierras sesión se perderá.'
    : 'Tienes $pending movimientos sin sincronizar. Si cierras sesión se '
        'perderán.';

/// Pide confirmación antes de cerrar sesión con movimientos pendientes en la
/// cola offline, porque cerrar sesión la vacía. Devuelve `true` solo si el
/// usuario elige "Cerrar sesión igual".
Future<bool> confirmLogoutWithPending(BuildContext context, int pending) async {
  final bool? confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('¿Cerrar sesión?'),
      content: Text(logoutPendingMessage(pending)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Cerrar sesión igual'),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

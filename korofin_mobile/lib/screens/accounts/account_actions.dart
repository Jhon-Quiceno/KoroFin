import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../models/account.dart';
import '../../state/accounts/accounts_controller.dart';
import 'transfer_sheet.dart';

/// Ejecuta una acción sobre cuentas y muestra el mensaje del backend si falla.
Future<void> runAccountAction(
    BuildContext context, Future<void> Function() action) async {
  try {
    await action();
  } on ApiException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }
}

/// Pide los datos del traspaso y lo ejecuta. Exige dos cuentas activas.
Future<void> startTransfer(
  BuildContext context,
  WidgetRef ref, {
  int? fromAccountId,
}) async {
  final List<Account> active =
      (ref.read(accountsProvider).valueOrNull ?? const <Account>[])
          .where((Account a) => !a.archived)
          .toList(growable: false);
  if (active.length < 2) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Necesitas al menos dos cuentas para mover dinero.')));
    return;
  }
  final TransferFormData? data = await showTransferSheet(
    context,
    accounts: active,
    fromAccountId:
        active.any((a) => a.id == fromAccountId) ? fromAccountId : null,
  );
  if (data == null || !context.mounted) return;
  await runAccountAction(
    context,
    () => ref.read(accountsProvider.notifier).transfer(
          fromAccountId: data.fromAccountId,
          toAccountId: data.toAccountId,
          amount: data.amount,
          description: data.description,
        ),
  );
}

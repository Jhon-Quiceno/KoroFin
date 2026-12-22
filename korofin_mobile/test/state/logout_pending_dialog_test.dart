import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:korofin_mobile/screens/settings/logout_pending_dialog.dart';

Future<bool?> _open(WidgetTester tester, int pending, String button) async {
  bool? result;
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => TextButton(
        onPressed: () async =>
            result = await confirmLogoutWithPending(context, pending),
        child: const Text('abrir'),
      ),
    ),
  ));
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  expect(find.text(logoutPendingMessage(pending)), findsOneWidget);
  await tester.tap(find.text(button));
  await tester.pumpAndSettle();
  return result;
}

void main() {
  test('el mensaje cuenta los movimientos pendientes', () {
    expect(logoutPendingMessage(3),
        'Tienes 3 movimientos sin sincronizar. Si cierras sesión se perderán.');
    expect(logoutPendingMessage(1),
        'Tienes 1 movimiento sin sincronizar. Si cierras sesión se perderá.');
  });

  testWidgets('Cerrar sesión igual confirma', (tester) async {
    expect(await _open(tester, 2, 'Cerrar sesión igual'), isTrue);
  });

  testWidgets('Cancelar no cierra la sesión', (tester) async {
    expect(await _open(tester, 2, 'Cancelar'), isFalse);
  });
}

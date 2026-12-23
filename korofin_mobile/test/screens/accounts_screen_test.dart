import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:korofin_mobile/core/network/api_exception.dart';
import 'package:korofin_mobile/data/formatters.dart';
import 'package:korofin_mobile/models/account.dart';
import 'package:korofin_mobile/screens/accounts/account_detail_screen.dart';
import 'package:korofin_mobile/screens/accounts/accounts_screen.dart';
import 'package:korofin_mobile/state/accounts/accounts_controller.dart';
import 'package:korofin_mobile/theme/app_theme.dart';

import '../support/fake_accounts.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es_CO');
  });

  Future<void> pump(WidgetTester tester, FakeAccountRepository repo,
      [Widget screen = const AccountsScreen()]) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: <Override>[accountRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp(theme: AppTheme.light(), home: screen),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String picker, String text) async {
    await tester.tap(find.byKey(ValueKey<String>(picker)));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(text).last);
    await tester.pumpAndSettle();
  }

  testWidgets('el total suma solo las activas y muestra el avance de la meta',
      (tester) async {
    final repo = FakeAccountRepository();
    repo.accounts = <Account>[
      ...repo.accounts,
      const Account(
          id: 3,
          name: 'Vieja',
          type: AccountType.cash,
          currentBalance: 7,
          archived: true),
    ];
    await pump(tester, repo);

    expect(find.text(AppFormatters.currency(150000)), findsOneWidget);
    expect(find.textContaining('25 % de'), findsOneWidget);
    expect(find.text('Archivadas'), findsOneWidget);
  });

  testWidgets('sin cuentas invita a crear la primera', (tester) async {
    final repo = FakeAccountRepository(<Account>[]);
    await pump(tester, repo);
    await tester.tap(find.text('Agregar cuenta'));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, 'Nombre'), 'Nequi');
    await tester.enterText(
        find.widgetWithText(TextField, 'Saldo actual (opcional)'), '20000');
    await tester.tap(find.text('Guardar cuenta'));
    await tester.pumpAndSettle();

    expect(repo.calls.single['name'], 'Nequi');
    expect(repo.calls.single['initialBalance'], 20000);
    expect(find.text('Nequi'), findsOneWidget);
  });

  testWidgets('traspasa entre cuentas y no deja repetir la misma',
      (tester) async {
    final repo = FakeAccountRepository();
    await pump(tester, repo);
    await tester.tap(find.text('Mover entre cuentas'));
    await tester.pumpAndSettle();

    await choose(tester, 'transfer-Desde', 'Nómina');
    final DropdownButton<int> to = tester.widget<DropdownButton<int>>(
        find.byKey(const ValueKey<String>('transfer-Hacia')));
    expect(to.items!.map((i) => i.value), <int>[2]);
    await choose(tester, 'transfer-Hacia', 'Viaje');

    await tester.enterText(find.widgetWithText(TextField, 'Monto'), '100001');
    await tester.tap(find.text('Mover dinero'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Saldo insuficiente'), findsOneWidget);
    expect(repo.calls, isEmpty);

    await tester.enterText(find.widgetWithText(TextField, 'Monto'), '30000');
    await tester.tap(find.text('Mover dinero'));
    await tester.pumpAndSettle();
    expect(repo.calls.single, <String, Object?>{
      'op': 'transfer',
      'from': 1,
      'to': 2,
      'amount': 30000.0,
    });
  });

  testWidgets('el detalle muestra el libro con signo y exige motivo al ajustar',
      (tester) async {
    final repo = FakeAccountRepository()
      ..ledger = <AccountMovement>[
        AccountMovement(
            id: 1,
            type: AccountMovementType.deposit,
            amount: 900,
            date: DateTime(2026, 12, 1)),
        AccountMovement(
            id: 2,
            type: AccountMovementType.transferOut,
            amount: 400,
            date: DateTime(2026, 12, 1)),
      ];
    await pump(tester, repo, const AccountDetailScreen(accountId: 1));
    expect(find.text('+${AppFormatters.currency(900)}'), findsOneWidget);
    expect(find.text('-${AppFormatters.currency(400)}'), findsOneWidget);

    await tester.tap(find.text('Ajustar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restar'));
    await tester.enterText(find.widgetWithText(TextField, 'Monto'), '500');
    await tester.tap(find.text('Guardar ajuste'));
    await tester.pumpAndSettle();
    expect(find.text('Escribe el motivo del ajuste.'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Motivo'), 'Conteo');
    await tester.tap(find.text('Guardar ajuste'));
    await tester.pumpAndSettle();
    expect(repo.calls.single, <String, Object?>{
      'op': 'adjust',
      'id': 1,
      'credit': false,
      'amount': 500.0,
      'note': 'Conteo',
    });
  });

  testWidgets('no archiva una cuenta con saldo', (tester) async {
    final repo = FakeAccountRepository();
    await pump(tester, repo, const AccountDetailScreen(accountId: 1));
    await tester.tap(find.byTooltip('Archivar'));
    await tester.pumpAndSettle();

    expect(find.textContaining('deja la cuenta en cero'), findsOneWidget);
    expect(repo.calls, isEmpty);
  });

  testWidgets('un rechazo del backend se muestra al usuario', (tester) async {
    final repo = FakeAccountRepository(<Account>[
      const Account(
          id: 1, name: 'Vacía', type: AccountType.bank, currentBalance: 0),
    ])
      ..error = const ApiException(message: 'Tiene saldo', statusCode: 400);
    await pump(tester, repo, const AccountDetailScreen(accountId: 1));
    await tester.tap(find.byTooltip('Archivar'));
    await tester.pumpAndSettle();

    expect(find.text('Tiene saldo'), findsOneWidget);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:korofin_mobile/data/repositories/card_repository.dart';
import 'package:korofin_mobile/data/repositories/debt_repository.dart';
import 'package:korofin_mobile/models/account.dart';
import 'package:korofin_mobile/models/credit_card.dart';
import 'package:korofin_mobile/models/debt.dart';
import 'package:korofin_mobile/models/movement.dart';
import 'package:korofin_mobile/models/page_response.dart';
import 'package:korofin_mobile/screens/movements/transaction_form_sheet.dart';
import 'package:korofin_mobile/state/accounts/accounts_controller.dart';
import 'package:korofin_mobile/state/cards/cards_controller.dart';
import 'package:korofin_mobile/state/debts/debts_controller.dart';
import 'package:korofin_mobile/theme/app_theme.dart';

import '../support/fake_accounts.dart';

class _NoCards implements CardRepository {
  @override
  Future<PageResponse<CreditCard>> list({int page = 0, int size = 50}) async =>
      const PageResponse<CreditCard>(
          content: <CreditCard>[],
          page: 0,
          totalElements: 0,
          totalPages: 1,
          isLast: true);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _OneDebt implements DebtRepository {
  @override
  Future<PageResponse<Debt>> list({int page = 0, int size = 20}) async =>
      const PageResponse<Debt>(
          content: <Debt>[
            Debt(id: 8, name: 'Moto', totalAmount: 5000, remainingAmount: 3000),
          ],
          page: 0,
          totalElements: 1,
          totalPages: 1,
          isLast: true);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es_CO');
  });

  MovementFormResult? result;
  final Finder accountPicker = find.byKey(const ValueKey<String>('account-link'));

  late FakeAccountRepository repo;

  Future<void> openForm(
    WidgetTester tester, {
    MovementType type = MovementType.expense,
    List<Account>? accounts,
    Movement? initial,
    bool allowLinks = true,
  }) async {
    result = null;
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    repo = FakeAccountRepository(accounts);
    await tester.pumpWidget(ProviderScope(
      overrides: <Override>[
        accountRepositoryProvider.overrideWithValue(repo),
        cardRepositoryProvider.overrideWithValue(_NoCards()),
        debtRepositoryProvider.overrideWithValue(_OneDebt()),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () async {
                result = await showTransactionForm(context,
                    type: type, initial: initial, allowLinks: allowLinks);
              },
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, Finder picker, String text) async {
    await tester.tap(picker);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(text).last);
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester, String amount) async {
    await tester.enterText(find.byType(TextField).first, amount);
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
  }

  testWidgets('sin elegir cuenta el gasto va sin accountId', (tester) async {
    await openForm(tester);
    expect(find.text('Desde la cuenta'), findsOneWidget);
    expect(find.text('Sin cuenta'), findsOneWidget);

    await save(tester, '5000');

    expect(result!.draft.accountId, isNull);
  });

  testWidgets('el gasto lleva la cuenta elegida', (tester) async {
    await openForm(tester);
    await choose(tester, accountPicker, 'Nómina');

    await save(tester, '5000');

    expect(result!.draft.accountId, 1);
    expect(result!.draft.debtId, isNull);
  });

  testWidgets('el ingreso puede entrar a ahorros, aunque supere su saldo',
      (tester) async {
    await openForm(tester, type: MovementType.income);
    expect(find.text('A la cuenta'), findsOneWidget);
    await choose(tester, accountPicker, 'Viaje');

    await save(tester, '900000');

    expect(result!.type, MovementType.income);
    expect(result!.draft.accountId, 2);
  });

  testWidgets('un gasto mayor al saldo avisa y conserva el formulario',
      (tester) async {
    await openForm(tester);
    await choose(tester, accountPicker, 'Nómina');

    await save(tester, '100001');

    expect(find.textContaining('Saldo insuficiente'), findsOneWidget);
    expect(result, isNull);
  });

  testWidgets('al reabrir el formulario usa el saldo nuevo del backend',
      (tester) async {
    await openForm(tester);
    await save(tester, '1');
    // El saldo cambió fuera de esta pantalla (otro teléfono, otra sesión).
    repo.accounts = const <Account>[
      Account(
          id: 1,
          name: 'Nómina',
          type: AccountType.bank,
          currentBalance: 900000),
    ];
    result = null;
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await choose(tester, accountPicker, 'Nómina');

    await save(tester, '500000');

    expect(result!.draft.accountId, 1);
  });

  testWidgets('se puede gastar exactamente el saldo', (tester) async {
    await openForm(tester);
    await choose(tester, accountPicker, 'Nómina');

    await save(tester, '100000');

    expect(result!.draft.accountId, 1);
  });

  testWidgets('deuda y cuenta son excluyentes en ambos sentidos',
      (tester) async {
    await openForm(tester);
    final Finder debtPicker = find.descendant(
        of: find.ancestor(
            of: find.text('Aplicar a deuda'),
            matching: find.byType(InputDecorator)),
        matching: find.byType(DropdownButton<int?>));
    int? valueOf(Finder f) => tester.widget<DropdownButton<int?>>(f).value;

    await choose(tester, accountPicker, 'Nómina');
    await choose(tester, debtPicker, 'Moto');
    expect(valueOf(accountPicker), isNull);
    expect(valueOf(debtPicker), 8);

    await choose(tester, accountPicker, 'Nómina');
    expect(valueOf(debtPicker), isNull);

    await save(tester, '1000');
    expect(result!.draft.accountId, 1);
    expect(result!.draft.debtId, isNull);
  });

  testWidgets('pasar a crédito oculta y limpia la cuenta', (tester) async {
    await openForm(tester);
    await choose(tester, accountPicker, 'Nómina');

    final Finder method = find.byType(DropdownButton<PaymentMethod>);
    await choose(tester, method, 'Crédito');
    expect(accountPicker, findsNothing);

    await choose(tester, method, 'Efectivo');
    expect(tester.widget<DropdownButton<int?>>(accountPicker).value, isNull);
  });

  testWidgets('las archivadas no se ofrecen y sin activas no hay selector',
      (tester) async {
    await openForm(tester, accounts: const <Account>[
      Account(
          id: 5,
          name: 'Vieja',
          type: AccountType.bank,
          currentBalance: 0,
          archived: true),
    ]);
    expect(accountPicker, findsNothing);
  });

  testWidgets('un ingreso ya enlazado bloquea monto y fecha y lo explica',
      (tester) async {
    await openForm(
      tester,
      type: MovementType.income,
      allowLinks: false,
      initial: Movement(
        id: 1,
        type: MovementType.income,
        amount: 7000,
        date: DateTime(2026, 9, 1),
        accountMovementId: 30,
      ),
    );

    expect(tester.widget<TextField>(find.byType(TextField).first).enabled,
        isFalse);
    expect(find.textContaining('Está ligado a una cuenta'), findsOneWidget);
    expect(accountPicker, findsNothing);

    await tester.enterText(
        find.widgetWithText(TextField, 'Descripción (opcional)'), 'Sueldo');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(result!.draft.amount, 7000);
    expect(result!.draft.date, DateTime(2026, 9, 1));
    expect(result!.draft.description, 'Sueldo');
    expect(result!.draft.accountId, isNull);
  });
}

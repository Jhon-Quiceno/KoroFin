import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:korofin_mobile/data/repositories/card_repository.dart';
import 'package:korofin_mobile/data/repositories/debt_repository.dart';
import 'package:korofin_mobile/models/credit_card.dart';
import 'package:korofin_mobile/models/debt.dart';
import 'package:korofin_mobile/models/movement.dart';
import 'package:korofin_mobile/models/page_response.dart';
import 'package:korofin_mobile/screens/movements/transaction_form_sheet.dart';
import 'package:korofin_mobile/state/cards/cards_controller.dart';
import 'package:korofin_mobile/state/debts/debts_controller.dart';
import 'package:korofin_mobile/theme/app_theme.dart';

class _FakeCards implements CardRepository {
  _FakeCards(this.cards);
  final List<CreditCard> cards;

  @override
  Future<PageResponse<CreditCard>> list({int page = 0, int size = 50}) async =>
      PageResponse<CreditCard>(
          content: cards,
          page: 0,
          totalElements: cards.length,
          totalPages: 1,
          isLast: true);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _FakeDebts implements DebtRepository {
  @override
  Future<PageResponse<Debt>> list({int page = 0, int size = 20}) async {
    const List<Debt> debts = <Debt>[
      Debt(id: 8, name: 'Moto', totalAmount: 5000, remainingAmount: 3000),
      Debt(id: 9, name: 'Saldada', totalAmount: 100, remainingAmount: 0),
    ];
    return PageResponse<Debt>(
        content: debts,
        page: 0,
        totalElements: debts.length,
        totalPages: 1,
        isLast: true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

const CreditCard _visa = CreditCard(
  id: 5,
  name: 'Visa Gold',
  franchise: CardFranchise.visa,
  creditLimit: 1000000,
  monthlyRate: 2,
  cutoffDay: 1,
  paymentDueDay: 15,
  currentBalance: 0,
  availableCredit: 1000000,
);

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es_CO');
  });

  MovementFormResult? result;

  Future<void> openForm(
    WidgetTester tester, {
    List<CreditCard> cards = const <CreditCard>[_visa],
    Movement? initial,
  }) async {
    result = null;
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          cardRepositoryProvider.overrideWithValue(_FakeCards(cards)),
          debtRepositoryProvider.overrideWithValue(_FakeDebts()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    result = await showTransactionForm(
                      context,
                      type: MovementType.expense,
                      initial: initial,
                    );
                  },
                  child: const Text('abrir'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
  }

  Future<void> pickPaymentMethod(WidgetTester tester, String label) async {
    await tester.tap(find.byType(DropdownButton<PaymentMethod>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
  }

  testWidgets('con crédito aparece el selector de tarjeta y cuotas; con '
      'efectivo no', (tester) async {
    await openForm(tester);

    expect(find.text('Tarjeta'), findsNothing);
    expect(find.text('Cuotas (opcional)'), findsNothing);

    await pickPaymentMethod(tester, 'Crédito');

    expect(find.text('Tarjeta'), findsOneWidget);
    expect(find.text('Cuotas (opcional)'), findsOneWidget);
  });

  testWidgets('crédito oculta el selector de deuda y efectivo lo muestra',
      (tester) async {
    await openForm(tester);
    expect(find.text('Aplicar a deuda'), findsOneWidget);

    await pickPaymentMethod(tester, 'Crédito');
    expect(find.text('Aplicar a deuda'), findsNothing);

    await pickPaymentMethod(tester, 'Efectivo');
    expect(find.text('Aplicar a deuda'), findsOneWidget);
  });

  testWidgets('el selector de deuda solo lista deudas con saldo pendiente',
      (tester) async {
    await openForm(tester);

    await tester.tap(find.byType(DropdownButton<int?>));
    await tester.pumpAndSettle();

    expect(find.textContaining('Moto'), findsWidgets);
    expect(find.textContaining('Saldada'), findsNothing);
  });

  testWidgets('sin tarjetas registradas muestra el texto guía',
      (tester) async {
    await openForm(tester, cards: const <CreditCard>[]);

    await pickPaymentMethod(tester, 'Crédito');

    expect(find.text('Registra una tarjeta en Deudas y tarjetas'),
        findsOneWidget);
  });

  testWidgets('guardar con crédito sin tarjeta no deja avanzar',
      (tester) async {
    await openForm(tester);
    await tester.enterText(find.byType(TextField).first, '5000');
    await pickPaymentMethod(tester, 'Crédito');

    await save(tester);

    expect(find.text('Elegí la tarjeta con la que pagaste.'), findsOneWidget);
    expect(result, isNull);
    expect(find.text('Guardar'), findsOneWidget); // el sheet sigue abierto
  });

  testWidgets('crédito con tarjeta y cuotas devuelve el borrador enlazado',
      (tester) async {
    await openForm(tester);
    await tester.enterText(find.byType(TextField).first, '5000');
    await pickPaymentMethod(tester, 'Crédito');
    await tester.tap(find.byType(DropdownButton<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Visa Gold').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Cuotas (opcional)'), '6');

    await save(tester);

    final MovementDraft draft = result!.draft;
    expect(draft.paymentMethod, PaymentMethod.creditCard);
    expect(draft.cardId, 5);
    expect(draft.installmentCount, 6);
    expect(draft.debtId, isNull);
  });

  testWidgets('una sola cuota (1) se rechaza', (tester) async {
    await openForm(tester);
    await tester.enterText(find.byType(TextField).first, '5000');
    await pickPaymentMethod(tester, 'Crédito');
    await tester.tap(find.byType(DropdownButton<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Visa Gold').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Cuotas (opcional)'), '1');

    await save(tester);

    expect(find.textContaining('2 o más'), findsOneWidget);
    expect(result, isNull);
  });

  testWidgets('con deuda elegida el borrador lleva debtId y no cardId',
      (tester) async {
    await openForm(tester);
    await tester.enterText(find.byType(TextField).first, '5000');
    await tester.tap(find.byType(DropdownButton<int?>));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Moto').last);
    await tester.pumpAndSettle();

    await save(tester);

    expect(result!.draft.debtId, 8);
    expect(result!.draft.cardId, isNull);
    expect(result!.draft.installmentCount, isNull);
  });

  group('editar un gasto enlazado', () {
    final Movement linked = Movement(
      id: 1,
      type: MovementType.expense,
      amount: 7000,
      date: DateTime(2026, 9, 1),
      description: 'Compra',
      paymentMethod: PaymentMethod.creditCard,
      cardMovementId: 30,
    );

    testWidgets('deshabilita monto, fecha y medio de pago y muestra la nota',
        (tester) async {
      await openForm(tester, initial: linked);

      expect(tester.widget<TextField>(find.byType(TextField).first).enabled,
          isFalse);
      expect(
          tester
              .widget<DropdownButton<PaymentMethod>>(
                  find.byType(DropdownButton<PaymentMethod>))
              .onChanged,
          isNull);
      expect(find.textContaining('Está ligado a una deuda/tarjeta'),
          findsOneWidget);
      expect(find.text('Tarjeta'), findsNothing);
      expect(find.text('Aplicar a deuda'), findsNothing);
    });

    testWidgets('guardar conserva monto, fecha y medio, y permite cambiar la '
        'descripción', (tester) async {
      await openForm(tester, initial: linked);
      await tester.enterText(
          find.widgetWithText(TextField, 'Descripción (opcional)'), 'Nuevo');

      await save(tester);

      final MovementDraft draft = result!.draft;
      expect(draft.amount, 7000);
      expect(draft.date, DateTime(2026, 9, 1));
      expect(draft.paymentMethod, PaymentMethod.creditCard);
      expect(draft.description, 'Nuevo');
      expect(draft.hasLink, isFalse);
    });
  });
}

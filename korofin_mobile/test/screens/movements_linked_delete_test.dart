import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:korofin_mobile/core/network/api_exception.dart';
import 'package:korofin_mobile/data/repositories/expense_repository.dart';
import 'package:korofin_mobile/data/repositories/income_repository.dart';
import 'package:korofin_mobile/models/movement.dart';
import 'package:korofin_mobile/models/page_response.dart';
import 'package:korofin_mobile/screens/movements/movements_screen.dart';
import 'package:korofin_mobile/state/movements/movements_controller.dart';
import 'package:korofin_mobile/theme/app_theme.dart';

class _Expenses implements ExpenseRepository {
  final List<int> deleted = <int>[];
  final List<int> voided = <int>[];
  bool goneInBackend = false;
  ApiException? voidError;

  @override
  Future<void> voidMovement(int id) async {
    final ApiException? e = voidError;
    if (e != null) throw e;
    voided.add(id);
  }

  @override
  Future<PageResponse<Movement>> list({
    int page = 0,
    int size = 20,
    int? categoryId,
    DateTime? from,
    DateTime? to,
    PaymentMethod? paymentMethod,
  }) async {
    final DateTime now = DateTime.now();
    final List<Movement> items = <Movement>[
      Movement(
        id: 1,
        type: MovementType.expense,
        amount: 1000,
        date: now,
        description: 'Libre',
        paymentMethod: PaymentMethod.cash,
      ),
      Movement(
        id: 2,
        type: MovementType.expense,
        amount: 2000,
        date: now,
        description: 'Enlazado',
        paymentMethod: PaymentMethod.creditCard,
        cardMovementId: 9,
      ),
    ];
    return PageResponse<Movement>(
        content: goneInBackend
            ? items.where((m) => m.id != 2).toList()
            : items,
        page: 0,
        totalElements: 2,
        totalPages: 1,
        isLast: true);
  }

  @override
  Future<void> delete(int id) async => deleted.add(id);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Incomes implements IncomeRepository {
  @override
  Future<PageResponse<Movement>> list(
          {int page = 0, int size = 20, int? month, int? year}) async =>
      const PageResponse<Movement>(
          content: <Movement>[],
          page: 0,
          totalElements: 0,
          totalPages: 1,
          isLast: true);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es_CO');
  });

  late _Expenses expenses;

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    expenses = _Expenses();

    await tester.pumpWidget(ProviderScope(
      overrides: <Override>[
        expenseRepositoryProvider.overrideWithValue(expenses),
        incomeRepositoryProvider.overrideWithValue(_Incomes()),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(body: MovementsScreen()),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> swipe(WidgetTester tester, String text) async {
    await tester.drag(find.text(text), const Offset(-600, 0));
    await tester.pumpAndSettle();
  }

  testWidgets('deslizar un gasto enlazado lo anula, no lo borra',
      (tester) async {
    await pump(tester);
    await swipe(tester, 'Enlazado');
    expect(find.text('¿Anular el gasto?'), findsOneWidget);
    expect(find.textContaining('la tarjeta recupera ese cupo'), findsOneWidget);

    await tester.tap(find.text('Anular'));
    await tester.pumpAndSettle();

    expect(expenses.voided, <int>[2]);
    expect(expenses.deleted, isEmpty);
    expect(find.text('Enlazado'), findsNothing);
    expect(find.text('Libre'), findsOneWidget);
  });

  testWidgets('cancelar la anulación no cambia nada', (tester) async {
    await pump(tester);
    await swipe(tester, 'Enlazado');
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    expect(expenses.voided, isEmpty);
    expect(find.text('Enlazado'), findsOneWidget);
  });

  testWidgets('si el backend rechaza, el gasto se queda y se explica',
      (tester) async {
    await pump(tester);
    expenses.voidError =
        const ApiException(message: 'Ya tiene pagos', statusCode: 400);
    await swipe(tester, 'Enlazado');
    await tester.tap(find.text('Anular'));
    await tester.pumpAndSettle();

    expect(find.text('Ya tiene pagos'), findsOneWidget);
    expect(find.text('Enlazado'), findsOneWidget);
  });

  testWidgets('si no llega respuesta pero sí se anuló, la fila desaparece',
      (tester) async {
    await pump(tester);
    expenses
      ..goneInBackend = true
      ..voidError = const ApiException(
          message: 'Sin respuesta', isNetworkError: true);
    await swipe(tester, 'Enlazado');
    await tester.tap(find.text('Anular'));
    await tester.pumpAndSettle();

    expect(find.text('Enlazado'), findsNothing);
    expect(find.text('Libre'), findsOneWidget);
  });

  testWidgets('un gasto sin enlaces sigue borrándose como antes',
      (tester) async {
    await pump(tester);
    await swipe(tester, 'Libre');
    expect(find.text('¿Borrar el movimiento?'), findsOneWidget);
    await tester.tap(find.text('Borrar'));
    await tester.pumpAndSettle();

    expect(expenses.deleted, <int>[1]);
    expect(expenses.voided, isEmpty);
  });
}

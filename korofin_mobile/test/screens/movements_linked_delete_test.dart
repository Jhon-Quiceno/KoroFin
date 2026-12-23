import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:korofin_mobile/data/repositories/expense_repository.dart';
import 'package:korofin_mobile/data/repositories/income_repository.dart';
import 'package:korofin_mobile/models/movement.dart';
import 'package:korofin_mobile/models/page_response.dart';
import 'package:korofin_mobile/screens/movements/movements_screen.dart';
import 'package:korofin_mobile/state/movements/movements_controller.dart';
import 'package:korofin_mobile/theme/app_theme.dart';

class _Expenses implements ExpenseRepository {
  final List<int> deleted = <int>[];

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
        content: items,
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

  testWidgets('deslizar un gasto enlazado no lo borra y avisa por qué',
      (tester) async {
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final _Expenses expenses = _Expenses();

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

    await tester.drag(find.text('Enlazado'), const Offset(-600, 0));
    await tester.pumpAndSettle();

    expect(expenses.deleted, isEmpty);
    expect(find.textContaining('Está ligado a una deuda/tarjeta'),
        findsOneWidget);
    expect(find.text('¿Borrar el movimiento?'), findsNothing);

    // Un gasto sin enlaces sigue pidiendo confirmación como antes.
    await tester.drag(find.text('Libre'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('¿Borrar el movimiento?'), findsOneWidget);
  });
}

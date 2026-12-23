import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:korofin_mobile/core/network/api_client.dart';
import 'package:korofin_mobile/core/network/api_exception.dart';
import 'package:korofin_mobile/data/formatters.dart';
import 'package:korofin_mobile/data/repositories/budget_repository.dart';
import 'package:korofin_mobile/data/repositories/category_repository.dart';
import 'package:korofin_mobile/models/budget.dart';
import 'package:korofin_mobile/models/category.dart';
import 'package:korofin_mobile/screens/budgets/budgets_screen.dart';
import 'package:korofin_mobile/state/budgets/budgets_controller.dart';
import 'package:korofin_mobile/state/categories/categories_controller.dart';
import 'package:korofin_mobile/state/reports/financial_totals.dart';
import 'package:korofin_mobile/theme/app_theme.dart';

import '../support/capturing_adapter.dart';

Budget _budget(double spent, {double limit = 1000, int id = 1}) => Budget(
    categoryId: id, categoryName: 'Comida', monthlyAmount: limit, spent: spent);

class _FakeBudgets implements BudgetRepository {
  _FakeBudgets(this.items);

  List<Budget> items;
  int listCalls = 0;
  ApiException? error;
  final List<(int, double?)> writes = <(int, double?)>[];

  @override
  Future<List<Budget>> list() async {
    listCalls++;
    return items;
  }

  @override
  Future<void> save(int categoryId, double monthlyAmount) async {
    if (error != null) throw error!;
    writes.add((categoryId, monthlyAmount));
    items = <Budget>[_budget(0, limit: monthlyAmount, id: categoryId)];
  }

  @override
  Future<void> delete(int categoryId) async {
    writes.add((categoryId, null));
    items = <Budget>[];
  }
}

class _FakeCategories implements CategoryRepository {
  @override
  Future<List<Category>> list({CategoryKind? kind}) async => const <Category>[
        Category(id: 4, name: 'Mercado', kind: CategoryKind.expense),
        Category(id: 5, name: 'Sueldo', kind: CategoryKind.income),
      ];

  @override
  Future<void> delete(int id) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  test('niveles y porcentaje usan los mismos cortes que el backend', () {
    expect(_budget(799.99).level, BudgetLevel.ok);
    expect(_budget(800).level, BudgetLevel.warning);
    expect(_budget(999.99).level, BudgetLevel.warning);
    expect(_budget(1000).level, BudgetLevel.exceeded);
    // Ningún porcentaje exacto debe perder un punto por coma flotante.
    for (int cents = 1; cents <= 20000; cents += 7) {
      final double limit = cents / 100 * 5;
      expect(_budget(cents / 100 * 4, limit: limit).percent, 80,
          reason: '$cents');
    }
    expect(_budget(1300).remaining, -300);
  });

  test('el repositorio usa la categoría como identificador', () async {
    final a = CapturingAdapter();
    final repo = BudgetRepository(ApiClient(
        readAccessToken: () => 't', dio: Dio()..httpClientAdapter = a));
    await repo.save(4, 2500.5);
    expect(a.lastRequest.method, 'PUT');
    expect(a.lastRequest.path, '/api/budgets/4');
    expect(a.lastRequest.data, <String, dynamic>{'monthlyAmount': 2500.5});
    await repo.delete(4);
    expect(a.lastRequest.method, 'DELETE');
    expect(a.lastRequest.path, '/api/budgets/4');
  });

  test('se recarga con cada cambio de totales y al borrar una categoría',
      () async {
    final repo = _FakeBudgets(<Budget>[_budget(1)]);
    final c = ProviderContainer(overrides: <Override>[
      budgetRepositoryProvider.overrideWithValue(repo),
      categoryRepositoryProvider.overrideWithValue(_FakeCategories()),
    ]);
    addTearDown(c.dispose);
    await c.read(budgetsProvider.future);

    invalidateFinancialTotals(c.invalidate);
    await c.read(budgetsProvider.future);
    expect(repo.listCalls, 2);

    await c.read(categoriesProvider.future);
    await c.read(categoriesProvider.notifier).delete(4);
    await c.read(budgetsProvider.future);
    expect(repo.listCalls, 3);
  });

  Future<void> pump(WidgetTester tester, _FakeBudgets repo) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: <Override>[
        budgetRepositoryProvider.overrideWithValue(repo),
        categoryRepositoryProvider.overrideWithValue(_FakeCategories()),
      ],
      child: MaterialApp(theme: AppTheme.light(), home: const BudgetsScreen()),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('muestra cuánto queda o por cuánto se pasó', (tester) async {
    await pump(tester,
        _FakeBudgets(<Budget>[_budget(250), _budget(1300, id: 2)]));
    expect(find.text('25 %'), findsOneWidget);
    expect(find.text('Te quedan ${AppFormatters.currency(750)}'),
        findsOneWidget);
    expect(find.text('130 %'), findsOneWidget);
    expect(find.text('Te pasaste por ${AppFormatters.currency(300)}'),
        findsOneWidget);
  });

  testWidgets('crea un presupuesto solo con categorías de gasto',
      (tester) async {
    final repo = _FakeBudgets(<Budget>[]);
    await pump(tester, repo);
    await tester.tap(find.text('Agregar presupuesto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar presupuesto'));
    await tester.pumpAndSettle();
    expect(find.text('Elige una categoría.'), findsOneWidget);

    await tester.tap(find.text('Elige una categoría'));
    await tester.pumpAndSettle();
    expect(find.text('Sueldo'), findsNothing);
    await tester.tap(find.text('Mercado'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'Tope mensual'), '300000');
    await tester.tap(find.text('Guardar presupuesto'));
    await tester.pumpAndSettle();

    expect(repo.writes, <(int, double?)>[(4, 300000)]);
    expect(find.text('0 %'), findsOneWidget);
  });

  testWidgets('editar permite quitarlo', (tester) async {
    final repo = _FakeBudgets(<Budget>[_budget(250)]);
    await pump(tester, repo);
    await tester.tap(find.text('Comida'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quitar presupuesto'));
    await tester.pumpAndSettle();

    expect(repo.writes, <(int, double?)>[(1, null)]);
    expect(find.text('Sin presupuestos todavía'), findsOneWidget);
  });

  testWidgets('un rechazo del backend se muestra', (tester) async {
    final repo = _FakeBudgets(<Budget>[_budget(250)])
      ..error = const ApiException(message: 'No se pudo', statusCode: 400);
    await pump(tester, repo);
    await tester.tap(find.text('Comida'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar presupuesto'));
    await tester.pumpAndSettle();
    expect(find.text('No se pudo'), findsOneWidget);
  });
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:korofin_mobile/core/network/api_exception.dart';
import 'package:korofin_mobile/data/repositories/expense_repository.dart';
import 'package:korofin_mobile/data/repositories/income_repository.dart';
import 'package:korofin_mobile/models/account.dart';
import 'package:korofin_mobile/models/analysis.dart';
import 'package:korofin_mobile/models/movement.dart';
import 'package:korofin_mobile/models/page_response.dart';
import 'package:korofin_mobile/state/accounts/accounts_controller.dart';
import 'package:korofin_mobile/state/dashboard/dashboard_controller.dart';
import 'package:korofin_mobile/state/movements/movements_controller.dart';

import '../support/fake_accounts.dart';

const PageResponse<Movement> _empty = PageResponse<Movement>(
    content: <Movement>[],
    page: 0,
    totalElements: 0,
    totalPages: 1,
    isLast: true);

class _Expenses implements ExpenseRepository {
  @override
  Future<PageResponse<Movement>> list({
    int page = 0,
    int size = 20,
    int? categoryId,
    DateTime? from,
    DateTime? to,
    PaymentMethod? paymentMethod,
  }) async =>
      _empty;

  @override
  Future<Movement> create(MovementDraft draft) async => Movement(
      id: 1,
      type: MovementType.expense,
      amount: draft.amount,
      date: draft.date);

  @override
  Future<void> voidMovement(int id) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Incomes implements IncomeRepository {
  @override
  Future<PageResponse<Movement>> list(
          {int page = 0, int size = 20, int? month, int? year}) async =>
      _empty;

  @override
  Future<Movement> create(MovementDraft draft) async => Movement(
      id: 1, type: MovementType.income, amount: draft.amount, date: draft.date);

  @override
  Future<void> voidMovement(int id) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _CountingDashboard extends DashboardController {
  _CountingDashboard(this.onLoad);

  final void Function() onLoad;

  @override
  Future<DashboardData> build() async {
    onLoad();
    return const DashboardData(
      summary: AnalysisSummary(
        year: 2026,
        month: 12,
        totalIncome: 0,
        totalExpense: 0,
        totalSavings: 0,
        savingsRate: 0,
        topExpenseCategories: <CategoryTotal>[],
        monthlySeries: <MonthlyTotal>[],
      ),
      recommendations: <Recommendation>[],
    );
  }
}

void main() {
  late FakeAccountRepository repo;
  late ProviderContainer container;

  setUp(() async {
    repo = FakeAccountRepository();
    container = ProviderContainer(overrides: <Override>[
      accountRepositoryProvider.overrideWithValue(repo),
      expenseRepositoryProvider.overrideWithValue(_Expenses()),
      incomeRepositoryProvider.overrideWithValue(_Incomes()),
    ]);
    addTearDown(container.dispose);
    await container.read(accountsProvider.future);
    await container.read(accountDetailProvider(1).future);
    await container.read(accountDetailProvider(2).future);
  });

  Future<void> readAll() async {
    await container.read(accountsProvider.future);
    await container.read(accountDetailProvider(1).future);
    await container.read(accountDetailProvider(2).future);
  }

  test('Inicio se recarga tras un traspaso y tras cada cambio de movimientos',
      () async {
    int loads = 0;
    final ProviderContainer c = ProviderContainer(overrides: <Override>[
      accountRepositoryProvider.overrideWithValue(repo),
      expenseRepositoryProvider.overrideWithValue(_Expenses()),
      incomeRepositoryProvider.overrideWithValue(_Incomes()),
      dashboardProvider.overrideWith(() => _CountingDashboard(() => loads++)),
    ]);
    addTearDown(c.dispose);
    await c.read(dashboardProvider.future);
    await c.read(movementsProvider(MovementType.expense).future);
    final notifier = c.read(movementsProvider(MovementType.expense).notifier);

    await c
        .read(accountsProvider.notifier)
        .transfer(fromAccountId: 1, toAccountId: 2, amount: 1);
    await c.read(dashboardProvider.future);
    expect(loads, 2);

    await notifier
        .add(MovementDraft(amount: 10, date: DateTime(2026, 12, 1)));
    await c.read(dashboardProvider.future);
    expect(loads, 3);

    await notifier.voidMovement(1);
    await c.read(dashboardProvider.future);
    expect(loads, 4);
  });

  test('un traspaso recarga la lista y el detalle de ambas cuentas', () async {
    await container
        .read(accountsProvider.notifier)
        .transfer(fromAccountId: 1, toAccountId: 2, amount: 500);
    await readAll();

    expect(repo.calls.single,
        <String, Object?>{'op': 'transfer', 'from': 1, 'to': 2, 'amount': 500.0});
    expect(repo.listCalls, 2);
    expect(repo.getCalls, 4);
  });

  test('si el backend rechaza, propaga el error y recarga el saldo real',
      () async {
    repo.error =
        const ApiException(message: 'Saldo insuficiente', statusCode: 400);

    await expectLater(
      container
          .read(accountsProvider.notifier)
          .transfer(fromAccountId: 1, toAccountId: 2, amount: 500),
      throwsA(isA<ApiException>()),
    );
    await readAll();

    expect(repo.listCalls, 2);
    expect(repo.getCalls, 4);
  });

  test('refrescar conserva las cuentas visibles y recarga los detalles',
      () async {
    final Future<void> refreshing =
        container.read(accountsProvider.notifier).refresh();
    expect(container.read(accountsProvider).valueOrNull, hasLength(2));

    await refreshing;
    await readAll();
    expect(repo.listCalls, 2);
    expect(repo.getCalls, 4);
  });

  test('archivar reenvía los demás campos para que el PUT no los borre',
      () async {
    final Account account = Account(
      id: 2,
      name: 'Viaje',
      type: AccountType.savings,
      currentBalance: 0,
      bank: 'Nu',
      lastFour: '1234',
      targetAmount: 900,
      targetDate: DateTime(2027, 1, 1),
    );

    await container
        .read(accountsProvider.notifier)
        .setArchived(account, archived: true);

    expect(repo.calls.single, <String, Object?>{
      'op': 'update',
      'id': 2,
      'name': 'Viaje',
      'bank': 'Nu',
      'lastFour': '1234',
      'targetAmount': 900.0,
      'targetDate': DateTime(2027, 1, 1),
      'archived': true,
    });
  });

  for (final MovementType type in MovementType.values) {
    test('crear un ${type.name} con cuenta refresca su saldo', () async {
      await container.read(movementsProvider(type).future);

      await container.read(movementsProvider(type).notifier).add(MovementDraft(
          amount: 10, date: DateTime(2026, 12, 1), accountId: 1));
      await readAll();

      expect(repo.listCalls, 2);
      expect(repo.getCalls, 3); // solo el detalle de la cuenta 1
    });
  }

  for (final MovementType type in MovementType.values) {
    test('anular un ${type.name} recarga cuentas y detalles', () async {
      await container.read(movementsProvider(type).future);

      await container.read(movementsProvider(type).notifier).voidMovement(1);
      await readAll();

      expect(repo.listCalls, 2);
      expect(repo.getCalls, 4);
    });
  }

  test('crear un movimiento sin cuenta no las recarga', () async {
    await container.read(movementsProvider(MovementType.expense).future);

    await container
        .read(movementsProvider(MovementType.expense).notifier)
        .add(MovementDraft(amount: 10, date: DateTime(2026, 12, 1)));
    await readAll();

    expect(repo.listCalls, 1);
    expect(repo.getCalls, 2);
  });
}

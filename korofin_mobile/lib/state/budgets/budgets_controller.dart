import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../data/repositories/budget_repository.dart';
import '../../models/budget.dart';

final budgetRepositoryProvider = Provider<BudgetRepository>(
  (ref) => BudgetRepository(ref.read(apiClientProvider)),
);

/// Presupuestos del mes en curso. Su avance depende de los gastos, así que
/// `invalidateFinancialTotals` lo recarga tras cada cambio de movimientos.
final budgetsProvider =
    AsyncNotifierProvider<BudgetsController, List<Budget>>(
        BudgetsController.new);

class BudgetsController extends AsyncNotifier<List<Budget>> {
  BudgetRepository get _repo => ref.read(budgetRepositoryProvider);

  @override
  Future<List<Budget>> build() => _repo.list();

  Future<void> save(int categoryId, double monthlyAmount) async {
    await _repo.save(categoryId, monthlyAmount);
    ref.invalidateSelf();
  }

  Future<void> remove(int categoryId) async {
    await _repo.delete(categoryId);
    ref.invalidateSelf();
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../data/repositories/account_repository.dart';
import '../../models/account.dart';
import '../reports/financial_totals.dart';

final accountRepositoryProvider = Provider<AccountRepository>(
  (ref) => AccountRepository(ref.read(apiClientProvider)),
);

/// Todas las cuentas del usuario, incluidas las archivadas.
final accountsProvider =
    AsyncNotifierProvider<AccountsController, List<Account>>(
        AccountsController.new);

class AccountsController extends AsyncNotifier<List<Account>> {
  AccountRepository get _repo => ref.read(accountRepositoryProvider);

  @override
  Future<List<Account>> build() async => (await _repo.list()).content;

  /// Recarga la lista y los detalles conservando lo que ya se ve, para que el
  /// selector de cuenta y los totales no desaparezcan mientras tanto.
  Future<void> refresh() async {
    if (!state.hasValue) state = const AsyncValue<List<Account>>.loading();
    ref.invalidateSelf();
    ref.invalidate(accountDetailProvider);
    try {
      await future;
    } catch (_) {
      // La pantalla ya muestra el error a partir del estado.
    }
  }

  Future<void> create({
    required String name,
    required AccountType type,
    String? bank,
    String? lastFour,
    double? initialBalance,
    double? targetAmount,
    DateTime? targetDate,
  }) =>
      _thenReload(
        () => _repo.create(
          name: name,
          type: type,
          bank: bank,
          lastFour: lastFour,
          initialBalance: initialBalance,
          targetAmount: targetAmount,
          targetDate: targetDate,
        ),
      );

  Future<void> edit(
    int id, {
    required String name,
    String? bank,
    String? lastFour,
    double? targetAmount,
    DateTime? targetDate,
  }) =>
      _thenReload(
        () => _repo.update(
          id,
          name: name,
          bank: bank,
          lastFour: lastFour,
          targetAmount: targetAmount,
          targetDate: targetDate,
        ),
      );

  /// Archiva o reactiva. Reenvía los demás campos porque el PUT los reemplaza.
  Future<void> setArchived(Account account, {required bool archived}) =>
      _thenReload(
        () => _repo.update(
          account.id,
          name: account.name,
          bank: account.bank,
          lastFour: account.lastFour,
          targetAmount: account.targetAmount,
          targetDate: account.targetDate,
          archived: archived,
        ),
      );

  Future<void> adjust(
    int accountId, {
    required bool credit,
    required double amount,
    required String note,
  }) =>
      _thenReload(
        () => _repo.adjust(
          accountId,
          credit: credit,
          amount: amount,
          date: DateTime.now(),
          note: note,
        ),
      );

  Future<void> transfer({
    required int fromAccountId,
    required int toAccountId,
    required double amount,
    String? description,
  }) =>
      _thenReload(
        () => _repo.transfer(
          fromAccountId: fromAccountId,
          toAccountId: toAccountId,
          amount: amount,
          date: DateTime.now(),
          description: description,
        ),
      );

  /// Recarga listas y detalles pase lo que pase: tras un error (saldo
  /// insuficiente, o una respuesta que nunca llegó) el saldo en pantalla puede
  /// estar viejo, y con dinero manda siempre el del backend.
  Future<void> _thenReload(Future<void> Function() action) async {
    try {
      await action();
    } finally {
      ref.invalidateSelf();
      ref.invalidate(accountDetailProvider);
      invalidateFinancialTotals(ref.invalidate);
    }
  }
}

typedef AccountDetail = ({
  Account account,
  List<AccountMovement> movements,
  bool hasMore,
});

final accountDetailProvider =
    FutureProvider.family<AccountDetail, int>((ref, accountId) async {
  final AccountRepository repo = ref.read(accountRepositoryProvider);
  final Account account = await repo.get(accountId);
  final page = await repo.movements(accountId);
  return (account: account, movements: page.content, hasMore: page.hasMore);
});

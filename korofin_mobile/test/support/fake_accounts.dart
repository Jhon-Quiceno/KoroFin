import 'package:korofin_mobile/data/repositories/account_repository.dart';
import 'package:korofin_mobile/models/account.dart';
import 'package:korofin_mobile/models/page_response.dart';

/// Repositorio de cuentas en memoria: guarda las llamadas y, si [error] no es
/// `null`, falla en cualquier escritura.
class FakeAccountRepository implements AccountRepository {
  FakeAccountRepository([List<Account>? accounts])
      : accounts = accounts ??
            <Account>[
              const Account(
                  id: 1,
                  name: 'Nómina',
                  type: AccountType.bank,
                  currentBalance: 100000),
              const Account(
                  id: 2,
                  name: 'Viaje',
                  type: AccountType.savings,
                  currentBalance: 50000,
                  targetAmount: 200000),
            ];

  List<Account> accounts;
  List<AccountMovement> ledger = <AccountMovement>[];
  Object? error;
  int listCalls = 0;
  int getCalls = 0;
  final List<Map<String, Object?>> calls = <Map<String, Object?>>[];

  void _record(Map<String, Object?> call) {
    calls.add(call);
    final Object? e = error;
    if (e != null) throw e;
  }

  @override
  Future<PageResponse<Account>> list({int page = 0, int size = 100}) async {
    listCalls++;
    return PageResponse<Account>(
        content: List<Account>.of(accounts),
        page: 0,
        totalElements: accounts.length,
        totalPages: 1,
        isLast: true);
  }

  @override
  Future<Account> get(int id) async {
    getCalls++;
    return accounts.firstWhere((a) => a.id == id);
  }

  @override
  Future<PageResponse<AccountMovement>> movements(int accountId,
          {int page = 0, int size = 50}) async =>
      PageResponse<AccountMovement>(
          content: ledger,
          page: 0,
          totalElements: ledger.length,
          totalPages: 1,
          isLast: true);

  @override
  Future<Account> create({
    required String name,
    required AccountType type,
    String? bank,
    String? lastFour,
    double? initialBalance,
    double? targetAmount,
    DateTime? targetDate,
  }) async {
    _record(<String, Object?>{
      'op': 'create',
      'name': name,
      'type': type,
      'bank': bank,
      'initialBalance': initialBalance,
      'targetAmount': targetAmount,
    });
    final Account created = Account(
        id: 99, name: name, type: type, currentBalance: initialBalance ?? 0);
    accounts = <Account>[created, ...accounts];
    return created;
  }

  @override
  Future<Account> update(
    int id, {
    required String name,
    String? bank,
    String? lastFour,
    double? targetAmount,
    DateTime? targetDate,
    bool? archived,
  }) async {
    _record(<String, Object?>{
      'op': 'update',
      'id': id,
      'name': name,
      'bank': bank,
      'lastFour': lastFour,
      'targetAmount': targetAmount,
      'targetDate': targetDate,
      'archived': archived,
    });
    return accounts.firstWhere((a) => a.id == id);
  }

  @override
  Future<void> adjust(
    int accountId, {
    required bool credit,
    required double amount,
    required DateTime date,
    required String note,
  }) async =>
      _record(<String, Object?>{
        'op': 'adjust',
        'id': accountId,
        'credit': credit,
        'amount': amount,
        'note': note,
      });

  @override
  Future<void> transfer({
    required int fromAccountId,
    required int toAccountId,
    required double amount,
    required DateTime date,
    String? description,
  }) async =>
      _record(<String, Object?>{
        'op': 'transfer',
        'from': fromAccountId,
        'to': toAccountId,
        'amount': amount,
      });
}

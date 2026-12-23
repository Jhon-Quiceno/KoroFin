import '../../core/network/api_client.dart';
import '../../models/account.dart';
import '../../models/movement.dart';
import '../../models/page_response.dart';

/// Acceso a `/api/accounts`, su libro de movimientos y los traspasos.
class AccountRepository {
  AccountRepository(this._client);

  final ApiClient _client;

  /// Trae también las archivadas: la app las filtra donde no aplican y así se
  /// pueden reactivar.
  Future<PageResponse<Account>> list({int page = 0, int size = 100}) async {
    final response = await _client.get(
      '/api/accounts',
      query: <String, dynamic>{
        'page': page,
        'size': size,
        'includeArchived': true,
      },
    );
    return PageResponse<Account>.fromJson(
      response.data as Map<String, dynamic>,
      Account.fromJson,
    );
  }

  Future<Account> get(int id) async {
    final response = await _client.get('/api/accounts/$id');
    return Account.fromJson(response.data as Map<String, dynamic>);
  }

  Future<Account> create({
    required String name,
    required AccountType type,
    String? bank,
    String? lastFour,
    double? initialBalance,
    double? targetAmount,
    DateTime? targetDate,
  }) async {
    final response =
        await _client.post('/api/accounts', body: <String, dynamic>{
      'name': name,
      'type': type.wire,
      'bank': ?bank,
      'lastFour': ?lastFour,
      'initialBalance': ?initialBalance,
      'targetAmount': ?targetAmount,
      'targetDate': ?_date(targetDate),
    });
    return Account.fromJson(response.data as Map<String, dynamic>);
  }

  /// El PUT reemplaza todos los campos editables: lo que no se mande queda en
  /// `null`. Solo [archived] se conserva si es `null`.
  Future<Account> update(
    int id, {
    required String name,
    String? bank,
    String? lastFour,
    double? targetAmount,
    DateTime? targetDate,
    bool? archived,
  }) async {
    final response =
        await _client.put('/api/accounts/$id', body: <String, dynamic>{
      'name': name,
      'bank': ?bank,
      'lastFour': ?lastFour,
      'targetAmount': ?targetAmount,
      'targetDate': ?_date(targetDate),
      'archived': ?archived,
    });
    return Account.fromJson(response.data as Map<String, dynamic>);
  }

  /// Libro de la cuenta, del más reciente al más antiguo.
  Future<PageResponse<AccountMovement>> movements(int accountId,
      {int page = 0, int size = 50}) async {
    final response = await _client.get(
      '/api/accounts/$accountId/movements',
      query: <String, dynamic>{'page': page, 'size': size},
    );
    return PageResponse<AccountMovement>.fromJson(
      response.data as Map<String, dynamic>,
      AccountMovement.fromJson,
    );
  }

  /// Corrección manual del saldo. [credit] suma; si es `false`, resta.
  Future<void> adjust(
    int accountId, {
    required bool credit,
    required double amount,
    required DateTime date,
    required String note,
  }) async {
    await _client.post(
      '/api/accounts/$accountId/adjustments',
      body: <String, dynamic>{
        'type': (credit
                ? AccountMovementType.adjustmentIn
                : AccountMovementType.adjustmentOut)
            .wire,
        'amount': amount,
        'date': _date(date),
        'note': note,
      },
    );
  }

  /// Mueve dinero entre dos cuentas. No es gasto ni ingreso.
  Future<void> transfer({
    required int fromAccountId,
    required int toAccountId,
    required double amount,
    required DateTime date,
    String? description,
  }) async {
    await _client.post('/api/accounts/transfers', body: <String, dynamic>{
      'fromAccountId': fromAccountId,
      'toAccountId': toAccountId,
      'amount': amount,
      'date': _date(date),
      'description': ?description,
    });
  }

  static String? _date(DateTime? date) =>
      date == null ? null : MovementDraft.isoDate(date);
}

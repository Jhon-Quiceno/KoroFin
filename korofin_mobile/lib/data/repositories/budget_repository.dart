import '../../core/network/api_client.dart';
import '../../models/budget.dart';

/// Acceso a `/api/budgets`. Un presupuesto se identifica por su categoría.
class BudgetRepository {
  BudgetRepository(this._client);

  final ApiClient _client;

  Future<List<Budget>> list() async {
    final response = await _client.get('/api/budgets');
    return (response.data as List<dynamic>)
        .map((e) => Budget.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  /// Crea o reemplaza el presupuesto de la categoría.
  Future<void> save(int categoryId, double monthlyAmount) async {
    await _client.put(
      '/api/budgets/$categoryId',
      body: <String, dynamic>{'monthlyAmount': monthlyAmount},
    );
  }

  Future<void> delete(int categoryId) async {
    await _client.delete('/api/budgets/$categoryId');
  }
}

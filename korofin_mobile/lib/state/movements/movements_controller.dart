import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/providers.dart';
import '../../data/repositories/expense_repository.dart';
import '../../data/repositories/income_repository.dart';
import '../../models/movement.dart';
import '../../models/page_response.dart';
import '../accounts/accounts_controller.dart';
import '../auth/auth_controller.dart';
import '../cards/cards_controller.dart';
import '../debts/debts_controller.dart';
import '../offline_queue/offline_queue_controller.dart';
import '../offline_queue/offline_queue_repository_provider.dart';
import '../reports/financial_totals.dart';

/// Resultado de [MovementsController.add], con el texto para el usuario.
enum AddOutcome {
  /// Se creó contra el backend.
  created('Movimiento guardado'),

  /// Sin conexión: quedó en el dispositivo y se sincroniza solo.
  queued('Sin conexión: se guardó en el dispositivo y se sincronizará '
      'automáticamente.'),

  /// El pedido salió pero no llegó respuesta: puede que ya exista en el
  /// backend. Queda retenido hasta que el usuario lo confirme.
  unconfirmed('El servidor no respondió a tiempo y puede que ya lo haya '
      'guardado. Revisa tus movimientos antes de tocar Sincronizar en Inicio.');

  const AddOutcome(this.message);

  final String message;
}

final expenseRepositoryProvider = Provider<ExpenseRepository>(
  (ref) => ExpenseRepository(ref.read(apiClientProvider)),
);

final incomeRepositoryProvider = Provider<IncomeRepository>(
  (ref) => IncomeRepository(ref.read(apiClientProvider)),
);

/// Lista paginada de movimientos de un tipo (gastos o ingresos). Una instancia
/// por [MovementType]. Acumula páginas con `loadMore` y mantiene la lista en
/// memoria tras crear/editar/borrar.
final movementsProvider = AsyncNotifierProvider.family<MovementsController,
    List<Movement>, MovementType>(MovementsController.new);

class MovementsController
    extends FamilyAsyncNotifier<List<Movement>, MovementType> {
  int _page = 0;
  bool _hasMore = true;
  bool _loadingMore = false;

  bool get hasMore => _hasMore;

  @override
  Future<List<Movement>> build(MovementType arg) async {
    _page = 0;
    return _fetchPage(0);
  }

  Future<List<Movement>> _fetchPage(int page) async {
    final PageResponse<Movement> result = arg == MovementType.expense
        ? await ref.read(expenseRepositoryProvider).list(page: page)
        : await ref.read(incomeRepositoryProvider).list(page: page);
    _hasMore = result.hasMore;
    return result.content;
  }

  List<Movement> get _current => state.valueOrNull ?? const <Movement>[];

  Future<void> refresh() async {
    _page = 0;
    state = const AsyncValue<List<Movement>>.loading();
    state = await AsyncValue.guard(() => _fetchPage(0));
  }

  Future<void> loadMore() async {
    if (_loadingMore || !_hasMore || state.isLoading) return;
    _loadingMore = true;
    try {
      final List<Movement> next = await _fetchPage(_page + 1);
      _page += 1;
      state = AsyncValue<List<Movement>>.data(<Movement>[..._current, ...next]);
    } on ApiException {
      // Silencioso: el próximo scroll reintenta.
    } finally {
      _loadingMore = false;
    }
  }

  /// Crea el movimiento contra el backend. Si falla por falta de conexión, en
  /// vez de propagar el error lo encola localmente (ver `OfflineQueueRepository`)
  /// para sincronizarlo automáticamente cuando vuelva la red — cualquier otro
  /// error (validación, servidor) sigue propagándose tal cual, como antes.
  Future<AddOutcome> add(MovementDraft draft) async {
    try {
      final Movement created = arg == MovementType.expense
          ? await ref.read(expenseRepositoryProvider).create(draft)
          : await ref.read(incomeRepositoryProvider).create(draft);
      state =
          AsyncValue<List<Movement>>.data(<Movement>[created, ..._current]);
      _invalidateLinked(draft);
      invalidateFinancialTotals(ref.invalidate);
      return AddOutcome.created;
    } on ApiException catch (error) {
      if (!error.isNetworkError) {
        // Un rechazo (cupo o saldo) suele indicar que la cifra local está vieja.
        _invalidateLinked(draft);
        rethrow;
      }

      // Encolar requiere saber a nombre de quién: crear un movimiento ya
      // exige estar autenticado, así que esto no debería pasar nunca en la
      // práctica. Si pasara, mejor propagar la falla de red original que
      // arriesgar una fila huérfana sin dueño en la cola.
      final int? userId = ref.read(authControllerProvider).user?.id;
      if (userId == null) rethrow;

      try {
        if (arg == MovementType.expense) {
          await ref
              .read(offlineQueueRepositoryProvider)
              .enqueueExpense(
                userId: userId,
                draft: draft,
                needsConfirmation: error.ambiguousAfterSend,
              );
        } else {
          await ref
              .read(offlineQueueRepositoryProvider)
              .enqueueIncome(
                userId: userId,
                draft: draft,
                needsConfirmation: error.ambiguousAfterSend,
              );
        }
      } catch (_) {
        // No se pudo ni encolar localmente (falla de almacenamiento): mejor
        // mostrar el error de red original que uno de storage sin manejar.
        throw error;
      }
      unawaited(
        ref.read(offlineQueueControllerProvider.notifier).refreshPendingCount(),
      );
      return error.ambiguousAfterSend
          ? AddOutcome.unconfirmed
          : AddOutcome.queued;
    }
  }

  /// Un movimiento con `cardId`/`debtId`/`accountId` movió el cupo de una
  /// tarjeta o el saldo de una deuda o cuenta en el backend: se refrescan sus
  /// listas y detalles.
  void _invalidateLinked(MovementDraft draft) {
    final int? cardId = draft.cardId;
    if (cardId != null) {
      ref.invalidate(cardsProvider);
      ref.invalidate(cardDetailProvider(cardId));
    }
    final int? debtId = draft.debtId;
    if (debtId != null) {
      ref.invalidate(debtsProvider);
      ref.invalidate(debtDetailProvider(debtId));
    }
    final int? accountId = draft.accountId;
    if (accountId != null) {
      ref.invalidate(accountsProvider);
      ref.invalidate(accountDetailProvider(accountId));
    }
  }

  Future<void> edit(int id, MovementDraft draft) async {
    final Movement updated = arg == MovementType.expense
        ? await ref.read(expenseRepositoryProvider).update(id, draft)
        : await ref.read(incomeRepositoryProvider).update(id, draft);
    state = AsyncValue<List<Movement>>.data(<Movement>[
      for (final Movement m in _current) if (m.id == id) updated else m,
    ]);
    invalidateFinancialTotals(ref.invalidate);
  }

  /// Anula un movimiento ligado a una cuenta, deuda o tarjeta. La respuesta no
  /// dice a cuál, así que se recargan todas; también si falla, porque un rechazo
  /// suele indicar que la cifra local está vieja.
  Future<void> voidMovement(int id) async {
    try {
      if (arg == MovementType.expense) {
        await ref.read(expenseRepositoryProvider).voidMovement(id);
      } else {
        await ref.read(incomeRepositoryProvider).voidMovement(id);
      }
      state = AsyncValue<List<Movement>>.data(
        _current.where((Movement m) => m.id != id).toList(growable: false),
      );
    } on ApiException catch (error) {
      // Sin respuesta, o ya no existe (404): puede que la anulación sí se haya
      // hecho, así que manda la lista del backend.
      if (error.isNetworkError || error.statusCode == 404) ref.invalidateSelf();
      rethrow;
    } finally {
      ref.invalidate(accountsProvider);
      ref.invalidate(accountDetailProvider);
      ref.invalidate(cardsProvider);
      ref.invalidate(cardDetailProvider);
      ref.invalidate(debtsProvider);
      ref.invalidate(debtDetailProvider);
      invalidateFinancialTotals(ref.invalidate);
    }
  }

  Future<void> remove(int id) async {
    if (arg == MovementType.expense) {
      await ref.read(expenseRepositoryProvider).delete(id);
    } else {
      await ref.read(incomeRepositoryProvider).delete(id);
    }
    state = AsyncValue<List<Movement>>.data(
      _current.where((Movement m) => m.id != id).toList(growable: false),
    );
    invalidateFinancialTotals(ref.invalidate);
  }
}

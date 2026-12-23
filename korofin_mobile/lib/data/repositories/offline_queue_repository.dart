import '../../core/network/api_exception.dart';
import '../../core/storage/offline_queue_store.dart';
import '../../models/movement.dart';
import '../../models/queued_movement.dart';
import 'expense_repository.dart';
import 'income_repository.dart';

/// Resultado de una corrida de sincronización.
class SyncResult {
  const SyncResult({
    required this.synced,
    required this.discarded,
    this.heldForConfirmation = 0,
    this.failed = 0,
    this.failureMessage,
  });

  final int synced;
  final int discarded;

  /// Gastos enlazados que el backend rechazó con 409 (cupo o saldo excedido):
  /// siguen en la cola con su mensaje, a la espera de que el usuario decida.
  final int failed;

  /// Mensaje del backend del primer fallo, para mostrárselo al usuario.
  final String? failureMessage;

  /// Ambiguas (ver `ApiException.ambiguousAfterSend`), a la espera de
  /// confirmación manual del usuario antes de reintentar.
  final int heldForConfirmation;

  bool get hadActivity =>
      synced > 0 || discarded > 0 || heldForConfirmation > 0 || failed > 0;
}

/// Cola de altas de gasto/ingreso creadas sin conexión (alcance acotado: solo
/// altas, no ediciones ni borrados, ni otros dominios).
///
/// La sincronización distingue tres tipos de falla porque tratarlas todas
/// igual es exactamente la forma en que una cola offline termina en un loop
/// infinito o perdiendo datos:
///
/// - **Fallo de red** (`ApiException.isNetworkError`) o **de sesión**
///   (401/403 tras agotar el refresh transparente del `ApiClient`): ni esta
///   ni las siguientes entradas van a poder sincronizar ahora mismo. Se
///   detiene todo el drenado en ese punto, preservando el orden FIFO para el
///   próximo intento (reconexión o re-login).
/// - **Timeout de recepción** (`ApiException.ambiguousAfterSend`): el pedido
///   sí salió, no se sabe si el backend lo procesó. Se marca
///   `needsConfirmation` y sigue con el resto; solo un reintento manual la
///   vuelve a intentar.
/// - **Borrado local fallido tras un envío exitoso**: el backend SÍ lo creó,
///   solo falló sacarlo de la cola. Se marca `alreadySent`: un reintento
///   manual solo reintenta el borrado, nunca vuelve a mandar el pedido.
/// - **400/409 en un movimiento enlazado a tarjeta/deuda/cuenta** (cupo o saldo excedido): no
///   se descarta; queda marcado como fallido con el mensaje del backend y solo
///   un reintento manual lo vuelve a mandar.
/// - **Fallo permanente del servidor** (400/404/409/422): el backend ya
///   respondió que el contenido en sí es inválido (ej. la categoría elegida
///   offline ya no existe). Reintentar nunca lo va a arreglar, así que esa
///   entrada puntual se descarta y se sigue con el resto — la alternativa
///   (no descartarla nunca) dejaría toda la cola trabada detrás de un ítem
///   irrecuperable.
/// - **Fallo ambiguo** (5xx, o cualquier código no mapeado arriba): puede ser
///   transitorio, así que se conserva para el próximo intento, pero con un
///   tope de reintentos (`_maxAmbiguousAttempts`) para que una entrada que
///   nunca va a poder sincronizar no quede reintentándose para siempre.
class OfflineQueueRepository {
  OfflineQueueRepository(
    this._store,
    this._expenses,
    this._incomes, {
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final OfflineQueueStore _store;
  final ExpenseRepository _expenses;
  final IncomeRepository _incomes;
  final DateTime Function() _now;

  static const Set<int> _permanentClientErrors = <int>{400, 404, 409, 422};

  static const int _maxAmbiguousAttempts = 5;

  Future<void> enqueueExpense({
    required int userId,
    required MovementDraft draft,
    bool needsConfirmation = false,
  }) =>
      _store.enqueue(
        userId: userId,
        type: MovementType.expense,
        draft: draft,
        createdAt: _now(),
        needsConfirmation: needsConfirmation,
      );

  Future<void> enqueueIncome({
    required int userId,
    required MovementDraft draft,
    bool needsConfirmation = false,
  }) =>
      _store.enqueue(
        userId: userId,
        type: MovementType.income,
        draft: draft,
        createdAt: _now(),
        needsConfirmation: needsConfirmation,
      );

  Future<int> pendingCount(int userId) async =>
      (await _store.pendingFor(userId)).length;

  Future<List<QueuedMovement>> pending(int userId) => _store.pendingFor(userId);

  /// Quita de la cola lo retenido (sin confirmar o rechazado), por decisión del
  /// usuario. Lo que todavía se sincroniza solo no se toca.
  Future<void> discardRetained(int userId) async {
    for (final QueuedMovement item in await _store.pendingFor(userId)) {
      if (item.needsConfirmation) await _store.remove(item.id);
    }
  }

  Future<SyncResult>? _inFlight;

  /// Sincroniza la cola de [userId] contra el backend, en orden FIFO.
  ///
  /// Nunca corre dos veces en paralelo: si ya hay una sincronización en
  /// curso (por ejemplo, se recuperó la red justo cuando el usuario abrió la
  /// app), la segunda llamada espera el mismo resultado en vez de reprocesar
  /// la cola — evita mandar el mismo movimiento dos veces al backend. Mismo
  /// mecanismo de single-flight que usa `ApiClient` para el refresh de
  /// sesión.
  /// [includeHeldForConfirmation] en `true` también reintenta las entradas
  /// `needsConfirmation` (solo debe venir de un reintento manual).
  Future<SyncResult> sync(int userId, {bool includeHeldForConfirmation = false}) {
    return _inFlight ??= _runSync(userId, includeHeldForConfirmation)
        .whenComplete(() => _inFlight = null);
  }

  Future<SyncResult> _runSync(int userId, bool includeHeldForConfirmation) async {
    int synced = 0;
    int discarded = 0;
    int heldForConfirmation = 0;
    int failed = 0;
    String? failureMessage;

    final List<QueuedMovement> queued = await _store.pendingFor(userId);
    for (final QueuedMovement item in queued) {
      if (item.needsConfirmation) {
        if (!includeHeldForConfirmation) {
          if (item.hasFailed) {
            failed++;
            failureMessage ??= item.failureMessage;
          } else {
            heldForConfirmation++;
          }
          continue;
        }
        if (item.alreadySent) {
          // El backend ya lo creó: nunca volver a mandarlo, solo reintentar
          // el borrado local que había fallado.
          try {
            await _store.remove(item.id);
            synced++;
          } catch (_) {
            heldForConfirmation++;
          }
          continue;
        }
      }
      try {
        await _send(item);
        try {
          await _store.remove(item.id);
          synced++;
        } catch (_) {
          // El backend ya lo creó: si no se pudo borrar de la cola local,
          // reintentar solo arriesga un duplicado real.
          await _store.markAlreadySent(item.id);
          heldForConfirmation++;
        }
      } on ApiException catch (error) {
        if (error.isNetworkError) {
          if (error.ambiguousAfterSend) {
            await _store.markNeedsConfirmation(item.id);
            heldForConfirmation++;
            continue;
          }
          break;
        }
        if (error.isUnauthorized) {
          break;
        }
        if ((error.statusCode == 400 || error.statusCode == 409) &&
            item.draft.hasLink) {
          // Cupo o saldo excedido (400 con mensaje de negocio; 409 por si el
          // backend lo usa para conflictos de enlace): no se pierde en silencio, el usuario
          // decide (por ejemplo, tras pagar la tarjeta, reintentar a mano).
          await _store.markFailed(item.id, error.message);
          failed++;
          failureMessage ??= error.message;
          continue;
        }
        if (_isPermanentFailure(error)) {
          await _store.remove(item.id);
          discarded++;
          continue;
        }
        if (item.attemptCount + 1 >= _maxAmbiguousAttempts) {
          await _store.remove(item.id);
          discarded++;
        } else {
          await _store.incrementAttempt(item.id);
        }
      }
    }

    return SyncResult(
      synced: synced,
      discarded: discarded,
      heldForConfirmation: heldForConfirmation,
      failed: failed,
      failureMessage: failureMessage,
    );
  }

  bool _isPermanentFailure(ApiException error) =>
      error.statusCode != null &&
      _permanentClientErrors.contains(error.statusCode);

  Future<void> _send(QueuedMovement item) => item.type == MovementType.expense
      ? _expenses.create(item.draft)
      : _incomes.create(item.draft);
}

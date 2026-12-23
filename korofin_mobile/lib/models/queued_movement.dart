import 'movement.dart';

/// Un movimiento (gasto o ingreso) creado sin conexión, pendiente de
/// sincronizar contra el backend.
///
/// Ver `OfflineQueueStore` para la persistencia y `OfflineQueueRepository`
/// para la lógica de sincronización.
class QueuedMovement {
  const QueuedMovement({
    required this.id,
    required this.userId,
    required this.type,
    required this.draft,
    required this.createdAt,
    this.attemptCount = 0,
    this.needsConfirmation = false,
    this.alreadySent = false,
    this.failureMessage,
  });

  /// Id local de la fila en la cola. No tiene relación con el id que asigne
  /// el backend una vez sincronizado.
  final int id;

  /// Dueño de la entrada. Ver el Javadoc de `OfflineQueueStore` sobre por qué
  /// este campo es central para evitar fugas de datos entre cuentas.
  final int userId;

  final MovementType type;
  final MovementDraft draft;
  final DateTime createdAt;

  /// Intentos de sincronización fallidos con una falla ambigua (ni de red ni
  /// permanente) desde que se encoló. Ver `_maxAmbiguousAttempts` en
  /// `OfflineQueueRepository`.
  final int attemptCount;

  /// `true` si una falla ambigua deja sin saber si ya se procesó: la
  /// sincronización automática no la reintenta sola, solo un reintento manual.
  final bool needsConfirmation;

  /// `true` si el backend YA creó el movimiento y solo falló borrarlo de la
  /// cola local: un reintento manual nunca debe volver a mandarlo, solo
  /// reintentar el borrado (ver `OfflineQueueRepository`).
  final bool alreadySent;

  /// Mensaje del backend cuando rechazó la entrada con un 409 (cupo o saldo
  /// excedido en un gasto enlazado). La entrada se conserva para que el
  /// usuario la vea y decida; no se descarta en silencio.
  final String? failureMessage;

  bool get hasFailed => failureMessage != null;

  QueuedMovement withAttempt(int count) => QueuedMovement(
        id: id,
        userId: userId,
        type: type,
        draft: draft,
        createdAt: createdAt,
        attemptCount: count,
        needsConfirmation: needsConfirmation,
        alreadySent: alreadySent,
        failureMessage: failureMessage,
      );

  QueuedMovement withNeedsConfirmation(bool value, {bool alreadySent = false}) =>
      QueuedMovement(
        id: id,
        userId: userId,
        type: type,
        draft: draft,
        createdAt: createdAt,
        attemptCount: attemptCount,
        needsConfirmation: value,
        alreadySent: alreadySent,
        failureMessage: failureMessage,
      );

  QueuedMovement withFailure(String message) => QueuedMovement(
        id: id,
        userId: userId,
        type: type,
        draft: draft,
        createdAt: createdAt,
        attemptCount: attemptCount,
        needsConfirmation: true,
        alreadySent: false,
        failureMessage: message,
      );
}

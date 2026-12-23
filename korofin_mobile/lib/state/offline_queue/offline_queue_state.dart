/// Estado observable de la cola offline: cuántos movimientos hay pendientes
/// de sincronizar y si hay una sincronización en curso ahora mismo.
class OfflineQueueState {
  const OfflineQueueState({
    required this.pendingCount,
    required this.syncing,
    this.lastDiscardedCount = 0,
    this.heldForConfirmationCount = 0,
    this.failedCount = 0,
    this.failureMessage,
  });

  const OfflineQueueState.initial() : this(pendingCount: 0, syncing: false);

  final int pendingCount;
  final bool syncing;

  /// Descartados en la última sincronización: se perdieron, hay que
  /// recrearlos a mano. Ver `SyncResult.discarded`.
  final int lastDiscardedCount;

  /// A la espera de confirmación manual antes de reintentar (riesgo de
  /// duplicado). Ver `SyncResult.heldForConfirmation`.
  final int heldForConfirmationCount;

  /// Gastos enlazados rechazados con 409 (cupo/saldo excedido) que siguen en
  /// la cola, y el mensaje del backend. Ver `SyncResult.failed`.
  final int failedCount;
  final String? failureMessage;

  bool get hasPending => pendingCount > 0;

  /// Entradas que esperan una decisión del usuario: reintentar o descartar.
  bool get hasRetained => heldForConfirmationCount > 0 || failedCount > 0;

  OfflineQueueState copyWith({
    int? pendingCount,
    bool? syncing,
    int? lastDiscardedCount,
    int? heldForConfirmationCount,
    int? failedCount,
    String? failureMessage,
    bool clearFailureMessage = false,
  }) =>
      OfflineQueueState(
        pendingCount: pendingCount ?? this.pendingCount,
        syncing: syncing ?? this.syncing,
        lastDiscardedCount: lastDiscardedCount ?? this.lastDiscardedCount,
        heldForConfirmationCount:
            heldForConfirmationCount ?? this.heldForConfirmationCount,
        failedCount: failedCount ?? this.failedCount,
        failureMessage:
            clearFailureMessage ? null : (failureMessage ?? this.failureMessage),
      );
}

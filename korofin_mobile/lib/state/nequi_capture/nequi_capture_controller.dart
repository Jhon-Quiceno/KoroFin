import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/notifications/local_notifications_gateway.dart';
import '../../core/notifications/nequi_notification_gateway.dart';
import '../../core/notifications/nequi_notification_parser.dart';
import '../../core/notifications/pending_nequi_match.dart';
import '../../core/providers.dart';
import '../../core/storage/nequi_seen_store.dart';
import '../../models/movement.dart';

/// `true` si el usuario ya activó el acceso a notificaciones del sistema para
/// la app. Lo lee la pantalla de permisos; se invalida tras volver de
/// Ajustes.
final nequiPermissionStatusProvider = FutureProvider<bool>(
  (ref) => ref.read(nequiNotificationGatewayProvider).isPermissionGranted(),
);

/// `true` si la app puede "Mostrar sobre otras apps", lo que le permite abrir
/// el formulario sola desde segundo plano.
final nequiOverlayStatusProvider = FutureProvider<bool>(
  (ref) =>
      ref.read(nequiNotificationGatewayProvider).isOverlayPermissionGranted(),
);

/// `true` si la app está excluida de la optimización de batería.
final nequiBatteryStatusProvider = FutureProvider<bool>(
  (ref) =>
      ref.read(nequiNotificationGatewayProvider).isBatteryOptimizationIgnored(),
);

final nequiCaptureControllerProvider =
    NotifierProvider<NequiCaptureController, PendingNequiMatch?>(
  NequiCaptureController.new,
);

/// Detecta pagos/envíos de Nequi con [NequiNotificationParser] y deja en
/// [state] el movimiento pendiente de confirmación (si hay alguno).
///
/// Quién muestra qué, según dónde esté la app:
/// - **abierta**: el movimiento queda en [state] y el formulario se abre solo
///   (ver `ScaffoldWithNav`);
/// - **en segundo plano o cerrada**: el listener nativo (`NequiBridge.kt`)
///   abre la app (si hay permiso de superposición) o publica un aviso de alta
///   prioridad como respaldo. Dart no puede hacerlo: con la app cerrada no
///   hay motor de Flutter. Al arrancar, el gateway entrega lo pendiente y acá
///   se revisa además la bandeja, y el formulario se abre con ese estado.
///
/// Nunca crea el movimiento por su cuenta: eso lo hace quien escuche este
/// estado, persistiendo solo cuando el usuario confirma. No hay registro
/// automático sin preguntar: ver `docs/nequi-captura.md` para el porqué.
class NequiCaptureController extends Notifier<PendingNequiMatch?>
    with WidgetsBindingObserver {
  /// Cuántas notificaciones ya ofrecidas se recuerdan. Solo hace falta cubrir
  /// las que pueden seguir en la bandeja.
  static const int _maxSeenKeys = 50;

  /// Dos avisos del mismo pago (push + aviso en la app, o una notificación
  /// actualizada) llegan con textos distintos pero con el mismo tipo, monto y
  /// contraparte en pocos minutos.
  static const Duration _duplicateWindow = Duration(minutes: 2);

  final Completer<void> _ready = Completer<void>();
  final List<PendingNequiMatch> _queue = <PendingNequiMatch>[];
  final List<String> _seenKeys = <String>[];
  final Map<String, DateTime> _recentSignatures = <String, DateTime>{};
  StreamSubscription<NequiRawNotification>? _subscription;

  /// Se completa cuando terminó el arranque (permisos y primera revisión de la
  /// bandeja). Útil en tests.
  Future<void> get ready => _ready.future;

  @override
  PendingNequiMatch? build() {
    WidgetsBinding.instance.addObserver(this);
    ref.onDispose(() {
      WidgetsBinding.instance.removeObserver(this);
      _subscription?.cancel();
    });
    unawaited(_init().whenComplete(() {
      if (!_ready.isCompleted) _ready.complete();
    }));
    return null;
  }

  NequiNotificationGateway get _notifications =>
      ref.read(nequiNotificationGatewayProvider);

  LocalNotificationsGateway get _localNotifications =>
      ref.read(localNotificationsGatewayProvider);

  NequiSeenStore get _seenStore => ref.read(nequiSeenStoreProvider);

  Future<void> _init() async {
    _seenKeys.addAll(await _seenStore.readKeys());

    await _localNotifications.initialize();
    await _localNotifications.requestPermission();

    _subscription = _notifications.notifications.listen(_onNotification);
    await _offerActiveNotifications();
  }

  // El parámetro se renombra a propósito: `state` ya es la propiedad de
  // [Notifier] que guarda el match pendiente.
  @override
  // ignore: avoid_renaming_method_parameters
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    if (lifecycle == AppLifecycleState.resumed) {
      unawaited(_offerActiveNotifications());
    }
  }

  void _onNotification(NequiRawNotification raw) {
    final PendingNequiMatch? match = _newMatch(raw);
    if (match != null) _enqueue(match);
  }

  /// Lo que siga en la bandeja se ofrece directo en el formulario.
  Future<void> _offerActiveNotifications() async {
    final List<NequiRawNotification> active =
        await _notifications.activeNotifications();
    for (final NequiRawNotification raw in active) {
      final PendingNequiMatch? match = _newMatch(raw);
      if (match != null) _enqueue(match);
    }
  }

  /// Devuelve el movimiento detectado en [raw], o `null` si no es un
  /// movimiento de Nequi o si ese pago ya se había ofrecido.
  PendingNequiMatch? _newMatch(NequiRawNotification raw) {
    if (raw.removed || !_looksLikeNequi(raw.packageName)) return null;

    final NequiParseResult result = NequiNotificationParser.parse(
      title: raw.title ?? '',
      body: raw.content ?? '',
    );
    final String key = '${raw.id}|${raw.title}|${raw.content}';
    final DateTime? date = raw.postTime;
    final PendingNequiMatch? match = switch (result) {
      NequiIgnored() => null,
      NequiIncomeDetected(amount: final amount, description: final description) =>
        PendingNequiMatch(
          type: MovementType.income,
          amount: amount,
          description: description,
          key: key,
          date: date,
        ),
      NequiExpenseDetected(amount: final amount, description: final description) =>
        PendingNequiMatch(
          type: MovementType.expense,
          amount: amount,
          description: description,
          key: key,
          date: date,
        ),
    };
    if (match == null || _seenKeys.contains(key)) return null;

    _seenKeys.add(key);
    if (_seenKeys.length > _maxSeenKeys) {
      _seenKeys.removeRange(0, _seenKeys.length - _maxSeenKeys);
    }
    unawaited(_seenStore.saveKeys(List<String>.of(_seenKeys)));

    return _isRecentDuplicate(match) ? null : match;
  }

  bool _isRecentDuplicate(PendingNequiMatch match) {
    // Monto 0 = envío sin monto: no hay con qué comparar, cada aviso cuenta.
    if (match.amount == 0) return false;
    final DateTime at = match.date ?? DateTime.now();
    final String signature =
        '${match.type.name}|${match.amount}|${match.description ?? ''}';
    final DateTime? previous = _recentSignatures[signature];
    _recentSignatures[signature] = at;
    return previous != null && at.difference(previous).abs() < _duplicateWindow;
  }

  /// `packageName` es best-effort: si no viene (`null`), no se bloquea nada
  /// acá — el gate real es que [NequiNotificationParser] haya reconocido el
  /// texto.
  bool _looksLikeNequi(String? packageName) =>
      packageName == null || packageName.toLowerCase().contains('nequi');

  void _enqueue(PendingNequiMatch match) {
    final bool alreadyQueued =
        match.key != null && _queue.any((queued) => queued.key == match.key);
    if (alreadyQueued) return;
    _queue.add(match);
    state ??= match;
  }

  /// Saca de la cola el movimiento que se estaba ofreciendo (se haya
  /// confirmado o cancelado) y pasa al siguiente, si hay.
  void dismiss() {
    if (_queue.isNotEmpty) _queue.removeAt(0);
    state = _queue.isEmpty ? null : _queue.first;
  }

  Future<bool> requestPermission() => _notifications.requestPermission();

  Future<void> openAppDetails() => _notifications.openAppDetails();

  Future<void> requestOverlayPermission() => _notifications.openOverlaySettings();

  Future<void> openBatterySettings() => _notifications.openBatterySettings();
}

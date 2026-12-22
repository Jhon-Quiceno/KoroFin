import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:korofin_mobile/core/notifications/local_notifications_gateway.dart';
import 'package:korofin_mobile/core/notifications/nequi_notification_gateway.dart';
import 'package:korofin_mobile/core/notifications/pending_nequi_match.dart';
import 'package:korofin_mobile/core/providers.dart';
import 'package:korofin_mobile/core/storage/nequi_seen_store.dart';
import 'package:korofin_mobile/models/movement.dart';
import 'package:korofin_mobile/state/nequi_capture/nequi_capture_controller.dart';

class _FakeNequiGateway implements NequiNotificationGateway {
  final StreamController<NequiRawNotification> controller =
      StreamController<NequiRawNotification>.broadcast();

  /// Lo que sigue en la bandeja del sistema.
  List<NequiRawNotification> active = <NequiRawNotification>[];

  bool listenerGranted = true;
  bool overlayGranted = false;
  bool batteryIgnored = false;
  final List<String> opened = <String>[];

  @override
  Stream<NequiRawNotification> get notifications => controller.stream;

  @override
  Future<List<NequiRawNotification>> activeNotifications() async => active;

  @override
  Future<bool> isPermissionGranted() async => listenerGranted;

  @override
  Future<bool> requestPermission() async {
    opened.add('listener');
    return listenerGranted;
  }

  @override
  Future<void> openAppDetails() async => opened.add('appDetails');

  @override
  Future<bool> isOverlayPermissionGranted() async => overlayGranted;

  @override
  Future<void> openOverlaySettings() async => opened.add('overlay');

  @override
  Future<bool> isBatteryOptimizationIgnored() async => batteryIgnored;

  @override
  Future<void> openBatterySettings() async => opened.add('battery');
}

class _FakeLocalNotifications implements LocalNotificationsGateway {
  int permissionRequests = 0;

  @override
  Future<void> initialize() async {}

  @override
  Future<bool?> requestPermission() async {
    permissionRequests++;
    return true;
  }
}

NequiRawNotification _income({
  int id = 1,
  String amount = '1000',
  bool removed = false,
  DateTime? postTime,
}) =>
    NequiRawNotification(
      id: id,
      packageName: 'com.nequi.MobileApp',
      title: 'Envío',
      content: 'ANUAR MARRIAGA te envió $amount, ¡lo mejor!',
      postTime: postTime,
      removed: removed,
    );

class _Harness {
  _Harness({
    _FakeNequiGateway? gateway,
    _FakeLocalNotifications? local,
    NequiSeenStore? seen,
  })  : gateway = gateway ?? _FakeNequiGateway(),
        local = local ?? _FakeLocalNotifications(),
        seen = seen ?? InMemoryNequiSeenStore() {
    container = ProviderContainer(
      overrides: <Override>[
        nequiNotificationGatewayProvider.overrideWithValue(this.gateway),
        localNotificationsGatewayProvider.overrideWithValue(this.local),
        nequiSeenStoreProvider.overrideWithValue(this.seen),
      ],
    );
    addTearDown(container.dispose);
  }

  final _FakeNequiGateway gateway;
  final _FakeLocalNotifications local;
  final NequiSeenStore seen;
  late final ProviderContainer container;

  NequiCaptureController get notifier =>
      container.read(nequiCaptureControllerProvider.notifier);

  PendingNequiMatch? get pending =>
      container.read(nequiCaptureControllerProvider);

  Future<void> start() => notifier.ready;

  Future<void> emit(NequiRawNotification raw) async {
    gateway.controller.add(raw);
    await Future<void>.delayed(Duration.zero);
  }

  void toBackground() =>
      notifier.didChangeAppLifecycleState(AppLifecycleState.paused);

  Future<void> toForeground() async {
    notifier.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('un ingreso de Nequi deja el movimiento pendiente para abrir el formulario',
      () async {
    final h = _Harness();
    await h.start();

    await h.emit(_income());

    expect(h.pending?.type, MovementType.income);
    expect(h.pending?.amount, 1000);
    expect(h.pending?.description, 'Anuar Marriaga');
  });

  test(
      'con la app en segundo plano el movimiento también queda pendiente: el '
      'aviso/ventana lo muestra el listener nativo, no Dart', () async {
    final h = _Harness();
    await h.start();
    h.toBackground();

    await h.emit(_income());

    expect(h.pending?.amount, 1000);
  });

  test('la fecha del movimiento es la hora en que llegó la notificación', () async {
    final h = _Harness();
    await h.start();
    final DateTime posted = DateTime(2026, 12, 20, 18, 30);

    await h.emit(_income(postTime: posted));

    expect(h.pending?.toMovement().date, posted);
  });

  test('pide el permiso de notificaciones al arrancar', () async {
    final h = _Harness();
    await h.start();

    expect(h.local.permissionRequests, 1);
  });

  test('la misma notificación de Nequi se ofrece una sola vez', () async {
    final h = _Harness();
    await h.start();

    await h.emit(_income());
    h.notifier.dismiss();
    await h.emit(_income());

    expect(h.pending, isNull);
  });

  test(
      'dos notificaciones distintas del mismo pago (mismo tipo, monto y '
      'contraparte, en pocos minutos) se ofrecen una sola vez', () async {
    final h = _Harness();
    await h.start();
    final DateTime now = DateTime(2026, 12, 20, 10);

    await h.emit(_income(id: 1, amount: '25.000', postTime: now));
    h.notifier.dismiss();
    await h.emit(_income(
      id: 2,
      amount: '25.000',
      postTime: now.add(const Duration(seconds: 40)),
    ));

    expect(h.pending, isNull);
  });

  test('el mismo monto bastante después sí es otro movimiento', () async {
    final h = _Harness();
    await h.start();
    final DateTime now = DateTime(2026, 12, 20, 10);

    await h.emit(_income(id: 1, amount: '25.000', postTime: now));
    h.notifier.dismiss();
    await h.emit(_income(
      id: 2,
      amount: '25.000',
      postTime: now.add(const Duration(hours: 3)),
    ));

    expect(h.pending?.amount, 25000);
  });

  test('descartar la notificación de Nequi de la bandeja no la ofrece de nuevo',
      () async {
    final h = _Harness();
    await h.start();

    await h.emit(_income(removed: true));

    expect(h.pending, isNull);
  });

  test(
      'al abrir la app, ofrece las notificaciones de Nequi que llegaron con la '
      'app cerrada y siguen en la bandeja', () async {
    final gateway = _FakeNequiGateway()
      ..active = [_income(id: 7, amount: '8.000')];
    final h = _Harness(gateway: gateway);

    await h.start();

    expect(h.pending?.amount, 8000);
  });

  test('no vuelve a ofrecer en otro arranque una notificación ya ofrecida',
      () async {
    final seen = InMemoryNequiSeenStore();
    final first = _Harness(
      gateway: _FakeNequiGateway()..active = [_income(id: 7)],
      seen: seen,
    );
    await first.start();
    expect(first.pending, isNotNull);

    final second = _Harness(
      gateway: _FakeNequiGateway()..active = [_income(id: 7)],
      seen: seen,
    );
    await second.start();

    expect(second.pending, isNull);
  });

  test('al volver a la app, revisa la bandeja otra vez', () async {
    final h = _Harness();
    await h.start();
    h.toBackground();
    h.gateway.active = [_income(id: 9, amount: '3.000')];

    await h.toForeground();

    expect(h.pending?.amount, 3000);
  });

  test('varios movimientos pendientes se ofrecen de a uno, en orden', () async {
    final h = _Harness();
    await h.start();

    await h.emit(_income(id: 1, amount: '1000'));
    await h.emit(_income(id: 2, amount: '2000'));
    expect(h.pending?.amount, 1000);

    h.notifier.dismiss();
    expect(h.pending?.amount, 2000);

    h.notifier.dismiss();
    expect(h.pending, isNull);
  });

  test('una notificación de otra app con texto parecido se ignora', () async {
    final h = _Harness();
    await h.start();

    await h.emit(const NequiRawNotification(
      id: 3,
      packageName: 'com.whatsapp',
      title: 'Juan',
      content: 'Pedro te envió 1000, ¡lo mejor!',
    ));

    expect(h.pending, isNull);
  });

  test('una notificación de Nequi que no es un movimiento se ignora', () async {
    final h = _Harness();
    await h.start();

    await h.emit(const NequiRawNotification(
      id: 4,
      packageName: 'com.nequi.MobileApp',
      title: 'Resumen semanal',
      content: 'Revisá tu resumen de gastos de esta semana en Nequi.',
    ));

    expect(h.pending, isNull);
  });

  test('un envío propio sin monto se ofrece como gasto con monto 0', () async {
    final h = _Harness();
    await h.start();

    await h.emit(const NequiRawNotification(
      id: 5,
      packageName: 'com.nequi.MobileApp',
      title: 'Tu plata llegó con éxito 💜',
      content: 'Envío exitoso, la plata ya está en el Nequi destino.',
    ));

    expect(h.pending?.type, MovementType.expense);
    expect(h.pending?.amount, 0);
  });

  group('permisos', () {
    test('lee el estado de cada permiso del gateway', () async {
      final gateway = _FakeNequiGateway()
        ..listenerGranted = true
        ..overlayGranted = true
        ..batteryIgnored = false;
      final h = _Harness(gateway: gateway);
      await h.start();

      expect(await h.container.read(nequiPermissionStatusProvider.future), isTrue);
      expect(await h.container.read(nequiOverlayStatusProvider.future), isTrue);
      expect(await h.container.read(nequiBatteryStatusProvider.future), isFalse);
    });

    test('cada acción abre la pantalla de ajustes correcta', () async {
      final h = _Harness();
      await h.start();

      await h.notifier.requestPermission();
      await h.notifier.openAppDetails();
      await h.notifier.requestOverlayPermission();
      await h.notifier.openBatterySettings();

      expect(h.gateway.opened, ['listener', 'appDetails', 'overlay', 'battery']);
    });
  });

  test('el payload de un match conserva la fecha', () {
    final DateTime date = DateTime(2026, 12, 1, 9, 15);
    final PendingNequiMatch? decoded = PendingNequiMatch.decode(
      PendingNequiMatch(
        type: MovementType.expense,
        amount: 10,
        key: 'k',
        date: date,
      ).encode(),
    );
    expect(decoded?.date, date);
  });
}

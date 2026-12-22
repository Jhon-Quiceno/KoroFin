import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// Notificación cruda de Android, recortada a los únicos campos que necesita
/// la captura de Nequi.
class NequiRawNotification {
  const NequiRawNotification({
    this.id,
    this.packageName,
    this.title,
    this.content,
    this.postTime,
    this.removed = false,
  });

  /// Id que la app de origen le dio a la notificación.
  final int? id;
  final String? packageName;
  final String? title;
  final String? content;

  /// Momento en que Android recibió la notificación.
  final DateTime? postTime;

  /// `true` cuando el evento avisa que la notificación se quitó de la bandeja,
  /// no que llegó una nueva.
  final bool removed;

  static NequiRawNotification fromMap(Map<Object?, Object?> map) {
    final Object? postTime = map['postTime'];
    return NequiRawNotification(
      id: (map['id'] as num?)?.toInt(),
      packageName: map['packageName'] as String?,
      title: map['title'] as String?,
      content: map['content'] as String?,
      postTime: postTime is num
          ? DateTime.fromMillisecondsSinceEpoch(postTime.toInt())
          : null,
    );
  }
}

/// Acceso al listener de notificaciones del sistema y a los permisos que la
/// captura necesita. Es una interfaz para poder inyectar un fake en los
/// tests: el código nativo solo existe en Android.
abstract interface class NequiNotificationGateway {
  /// Notificaciones de pago que llegan mientras el listener está vivo. Las que
  /// llegaron antes de que Dart escuchara se entregan al suscribirse.
  Stream<NequiRawNotification> get notifications;

  /// Notificaciones que siguen en la bandeja del sistema. Cubre las que
  /// llegaron con el listener desconectado.
  Future<List<NequiRawNotification>> activeNotifications();

  /// Acceso a notificaciones (el listener).
  Future<bool> isPermissionGranted();

  /// Abre los ajustes del sistema para que el usuario active el acceso a
  /// notificaciones. Devuelve el estado del permiso en ese momento, que
  /// normalmente todavía es `false`: el usuario lo concede después, en
  /// Ajustes.
  Future<bool> requestPermission();

  /// Abre "Información de la app" del sistema. Ahí se habilita la opción
  /// "Permitir ajustes restringidos", necesaria en Android 13+ cuando la app
  /// se instaló por APK y el acceso a notificaciones aparece bloqueado.
  Future<void> openAppDetails();

  /// "Mostrar sobre otras apps": permite abrir el formulario solo desde
  /// segundo plano (Android 10+ lo bloquea sin este permiso).
  Future<bool> isOverlayPermissionGranted();
  Future<void> openOverlaySettings();

  /// Sin restricciones de batería: evita que el sistema mate o desvincule el
  /// listener.
  Future<bool> isBatteryOptimizationIgnored();
  Future<void> openBatterySettings();
}

/// Implementación real sobre el canal propio `korofin/nequi` (ver
/// `NequiBridge.kt` y `NequiListenerService.kt`). Android-only: en cualquier
/// otra plataforma se comporta como si nunca hubiera permiso ni
/// notificaciones, sin lanzar.
class AndroidNequiNotificationGateway implements NequiNotificationGateway {
  AndroidNequiNotificationGateway() {
    _controller = StreamController<NequiRawNotification>.broadcast(
      onListen: _onListen,
      onCancel: _onCancel,
    );
  }

  static const MethodChannel _channel = MethodChannel('korofin/nequi');
  static const MethodChannel _appSettings = MethodChannel('korofin/app_settings');

  late final StreamController<NequiRawNotification> _controller;

  @override
  Stream<NequiRawNotification> get notifications {
    if (!Platform.isAndroid) return const Stream<NequiRawNotification>.empty();
    return _controller.stream;
  }

  Future<void> _onListen() async {
    _channel.setMethodCallHandler((MethodCall call) async {
      if (call.method == 'pendingAvailable') await _drainPending();
    });
    try {
      await _channel.invokeMethod<void>('setDartReady', true);
    } on PlatformException {
      return;
    }
    await _drainPending();
  }

  Future<void> _onCancel() async {
    _channel.setMethodCallHandler(null);
    try {
      await _channel.invokeMethod<void>('setDartReady', false);
    } on PlatformException {
      // Sin canal no hay nada que apagar.
    }
  }

  /// Recoge lo que el listener nativo dejó pendiente (incluye lo que llegó con
  /// la app cerrada, mientras el motor de Flutter no existía).
  Future<void> _drainPending() async {
    for (final NequiRawNotification raw in await _list('takePending')) {
      _controller.add(raw);
    }
  }

  Future<List<NequiRawNotification>> _list(String method) async {
    try {
      final List<Object?>? items = await _channel.invokeListMethod<Object?>(method);
      return <NequiRawNotification>[
        for (final Object? item in items ?? const <Object?>[])
          if (item is Map<Object?, Object?>) NequiRawNotification.fromMap(item),
      ];
    } on PlatformException {
      return const <NequiRawNotification>[];
    } on MissingPluginException {
      return const <NequiRawNotification>[];
    }
  }

  @override
  Future<List<NequiRawNotification>> activeNotifications() async {
    if (!Platform.isAndroid) return const <NequiRawNotification>[];
    return _list('activeNotifications');
  }

  Future<bool> _bool(String method) async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>(method) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> _open(MethodChannel channel, String method) async {
    if (!Platform.isAndroid) return;
    try {
      await channel.invokeMethod<bool>(method);
    } on PlatformException {
      // Algunos fabricantes no traen esa pantalla de ajustes: no es fatal.
    }
  }

  @override
  Future<bool> isPermissionGranted() => _bool('isListenerEnabled');

  // Se abre la pantalla con un canal propio, sin esperar un resultado; el
  // estado se vuelve a leer cuando la app se reanuda.
  @override
  Future<bool> requestPermission() async {
    await _open(_appSettings, 'openNotificationListenerSettings');
    return isPermissionGranted();
  }

  @override
  Future<void> openAppDetails() => _open(_appSettings, 'openAppDetails');

  @override
  Future<bool> isOverlayPermissionGranted() => _bool('isOverlayGranted');

  @override
  Future<void> openOverlaySettings() => _open(_channel, 'openOverlaySettings');

  @override
  Future<bool> isBatteryOptimizationIgnored() => _bool('isBatteryOptimizationIgnored');

  @override
  Future<void> openBatterySettings() => _open(_channel, 'openBatterySettings');
}

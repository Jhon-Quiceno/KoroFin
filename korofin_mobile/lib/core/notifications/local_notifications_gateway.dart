import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Permiso de notificaciones (Android 13+) que necesita el aviso de respaldo
/// de la captura de Nequi.
///
/// El aviso en sí ("¿agregar este movimiento?" con fullScreenIntent) lo
/// publica el listener nativo (`NequiBridge.kt`), porque tiene que funcionar
/// con la app cerrada, cuando no hay motor de Flutter para ejecutar Dart. Acá
/// solo queda lo que sí es de Dart. Es una interfaz para poder inyectar un
/// fake en los tests.
abstract interface class LocalNotificationsGateway {
  Future<void> initialize();

  /// Pide el permiso de notificaciones (Android 13+); `null` si no aplica.
  Future<bool?> requestPermission();
}

/// Implementación real sobre `flutter_local_notifications`. Android-only:
/// en cualquier otra plataforma es un no-op.
class FlutterLocalNotificationsGateway implements LocalNotificationsGateway {
  FlutterLocalNotificationsGateway({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  @override
  Future<void> initialize() async {
    if (!Platform.isAndroid) return;
    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
  }

  @override
  Future<bool?> requestPermission() async {
    if (!Platform.isAndroid) return null;
    return _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }
}

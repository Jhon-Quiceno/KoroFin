import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:korofin_mobile/core/auth/biometric_authenticator.dart';
import 'package:korofin_mobile/core/network/api_client.dart';
import 'package:korofin_mobile/core/network/connectivity_gateway.dart';
import 'package:korofin_mobile/core/notifications/local_notifications_gateway.dart';
import 'package:korofin_mobile/core/notifications/nequi_notification_gateway.dart';
import 'package:korofin_mobile/core/providers.dart';
import 'package:korofin_mobile/core/storage/lock_store.dart';
import 'package:korofin_mobile/core/storage/nequi_seen_store.dart';
import 'package:korofin_mobile/core/storage/offline_queue_store.dart';
import 'package:korofin_mobile/core/storage/session_store.dart';
import 'package:korofin_mobile/main.dart' show KoroFinApp;
import 'package:korofin_mobile/routes/app_router.dart';
import 'package:korofin_mobile/theme/theme_controller.dart';

import 'fake_backend.dart';

/// Superficie fija del harness: 390x844 lógicos a pixelRatio 2.
const Size kPhysicalSize = Size(780, 1688);
const double kPixelRatio = 2;

/// Directorio de salida (relativo a la raíz del paquete, donde corre
/// `flutter test`); `build/` ya está ignorado por git.
const String kOutputDir = 'build/visual';

/// La suite solo corre cuando se pide: `KOROFIN_VISUAL=1 flutter test test/visual`.
final bool kVisualEnabled = Platform.environment.containsKey('KOROFIN_VISUAL');

/// Registra Geist, Hanken Grotesk y los íconos de Material en el motor de
/// tests. Sin esto, `flutter test` dibuja todo el texto con la fuente de
/// prueba (cuadrados).
Future<void> loadVisualFonts() async {
  Future<void> load(String family, List<String> assets) async {
    final FontLoader loader = FontLoader(family);
    for (final String asset in assets) {
      loader.addFont(rootBundle.load(asset));
    }
    await loader.load();
  }

  await load('Geist', <String>['assets/fonts/Geist.ttf']);
  await load('HankenGrotesk', <String>['assets/fonts/HankenGrotesk.ttf']);
  try {
    await load('MaterialIcons', <String>['fonts/MaterialIcons-Regular.otf']);
  } catch (_) {
    // Si el bundle de tests ya trae los íconos, no hace falta.
  }
}

// --- Fakes de plataforma ----------------------------------------------------

class _FakeBiometrics implements BiometricAuthenticator {
  @override
  Future<bool> isAvailable() async => true;

  // Falla siempre: la pantalla de bloqueo se queda mostrando el botón de
  // reintento, que es el estado que se quiere auditar.
  @override
  Future<bool> authenticate({required String reason}) async => false;
}

class _FakeNequiGateway implements NequiNotificationGateway {
  @override
  Stream<NequiRawNotification> get notifications =>
      const Stream<NequiRawNotification>.empty();

  @override
  Future<List<NequiRawNotification>> activeNotifications() async =>
      const <NequiRawNotification>[];

  @override
  Future<bool> isPermissionGranted() async => false;

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<void> openAppDetails() async {}
}

class _FakeLocalNotifications implements LocalNotificationsGateway {
  @override
  Future<void> initialize({
    required void Function(String? payload) onNotificationTap,
  }) async {}

  @override
  Future<String?> consumeLaunchPayload() async => null;

  @override
  Future<void> showActionableNotification({
    required int id,
    required String title,
    required String body,
    required String payload,
  }) async {}

  @override
  Future<bool?> requestPermission() async => false;
}

// --- App --------------------------------------------------------------------

/// Una app lista para capturar: [KoroFinApp] real con backend falso y
/// plataforma falsa, dentro de un [RepaintBoundary].
class VisualApp {
  VisualApp._(this.adapter, this.boundaryKey, this.container);

  final FakeBackendAdapter adapter;
  final GlobalKey boundaryKey;
  final ProviderContainer container;

  GoRouter get router => container.read(goRouterProvider);
}

/// Monta la app y espera a que la sesión se resuelva.
///
/// [authenticated] decide si hay refresh token guardado (sesión restaurada) o
/// no (va al login). [lockEnabled] activa el bloqueo de la app, lo que manda a
/// `/lock` en cuanto la sesión se restaura.
Future<VisualApp> pumpVisualApp(
  WidgetTester tester, {
  required bool dark,
  bool authenticated = true,
  bool lockEnabled = false,
}) async {
  tester.view.physicalSize = kPhysicalSize;
  tester.view.devicePixelRatio = kPixelRatio;

  ThemeController.mode.value = dark ? ThemeMode.dark : ThemeMode.light;

  final FakeBackendAdapter adapter = FakeBackendAdapter(dark: dark);
  final InMemorySessionStore sessionStore = InMemorySessionStore();
  if (authenticated) await sessionStore.saveRefreshToken('visual-refresh');
  final InMemoryLockStore lockStore = InMemoryLockStore();
  if (lockEnabled) await lockStore.setEnabled(true);

  final GlobalKey boundaryKey = GlobalKey();
  final ProviderContainer container = ProviderContainer(
    overrides: [
      sessionStoreProvider.overrideWithValue(sessionStore),
      lockStoreProvider.overrideWithValue(lockStore),
      biometricAuthenticatorProvider.overrideWithValue(_FakeBiometrics()),
      offlineQueueStoreProvider.overrideWithValue(InMemoryOfflineQueueStore()),
      connectivityGatewayProvider
          .overrideWithValue(FakeConnectivityGateway(connected: true)),
      nequiNotificationGatewayProvider.overrideWithValue(_FakeNequiGateway()),
      localNotificationsGatewayProvider
          .overrideWithValue(_FakeLocalNotifications()),
      nequiSeenStoreProvider.overrideWithValue(InMemoryNequiSeenStore()),
      apiClientProvider.overrideWith((ref) {
        final ApiClient client = ApiClient(
          readAccessToken: () => ref.read(accessTokenProvider),
          dio: Dio()..httpClientAdapter = adapter,
        );
        ref.onDispose(client.close);
        return client;
      }),
    ],
  );

  await tester.pumpWidget(
    RepaintBoundary(
      key: boundaryKey,
      child: UncontrolledProviderScope(
        container: container,
        child: const KoroFinApp(),
      ),
    ),
  );
  await pumpFor(tester, const Duration(milliseconds: 600));
  return VisualApp._(adapter, boundaryKey, container);
}

/// Desmonta la app y deja correr los timers pendientes (snackbars, animaciones
/// con retardo) para que el test no termine con timers vivos.
Future<void> disposeVisualApp(WidgetTester tester, VisualApp app) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 2));
  app.container.dispose();
  await tester.pump(const Duration(seconds: 1));
}

/// Avanza el reloj en pasos cortos. Evita `pumpAndSettle`, que no termina con
/// animaciones infinitas (shimmers, loaders).
Future<void> pumpFor(
  WidgetTester tester,
  Duration total, {
  Duration step = const Duration(milliseconds: 50),
}) async {
  Duration elapsed = Duration.zero;
  while (elapsed < total) {
    await tester.pump(step);
    elapsed += step;
  }
}

/// Navega con el router real y deja que los providers resuelvan.
Future<void> goTo(
  WidgetTester tester,
  VisualApp app,
  String location, {
  Duration settle = const Duration(milliseconds: 1500),
}) async {
  app.router.go(location);
  await pumpFor(tester, settle);
}

/// Guarda el PNG del [RepaintBoundary] de la app en
/// `build/visual/<light|dark>/<name>.png`.
Future<void> capture(
  WidgetTester tester,
  VisualApp app, {
  required bool dark,
  required String name,
}) =>
    captureBoundary(tester, app.boundaryKey, dark: dark, name: name);

/// Igual que [capture] pero sobre cualquier [RepaintBoundary] (por ejemplo el
/// del splash, que se monta sin router).
Future<void> captureBoundary(
  WidgetTester tester,
  GlobalKey boundaryKey, {
  required bool dark,
  required String name,
}) async {
  final String path = '$kOutputDir/${dark ? 'dark' : 'light'}/$name.png';
  await tester.runAsync(() async {
    final RenderRepaintBoundary boundary = boundaryKey.currentContext!
        .findRenderObject()! as RenderRepaintBoundary;
    final ui.Image image = await boundary.toImage(pixelRatio: kPixelRatio);
    final ByteData? bytes =
        await image.toByteData(format: ui.ImageByteFormat.png);
    final File file = File(path);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

/// Un contexto vivo (el del primer Scaffold) para abrir sheets o empujar
/// rutas igual que lo haría la propia pantalla.
BuildContext liveContext(WidgetTester tester) =>
    tester.element(find.byType(Scaffold).first);

/// Un `WidgetRef` vivo, tomado del primer widget de Riverpod del árbol.
WidgetRef liveRef(WidgetTester tester) {
  final Finder finder = find.byWidgetPredicate(
    (w) => w is ConsumerWidget || w is ConsumerStatefulWidget,
  );
  return tester.element(finder.first) as WidgetRef;
}

/// Desplaza el primer scrollable vertical y deja asentar la pantalla.
Future<bool> scrollDown(WidgetTester tester, double pixels) async {
  final Finder scrollables = find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
  );
  if (scrollables.evaluate().isEmpty) return false;
  await tester.drag(scrollables.first, Offset(0, -pixels));
  await pumpFor(tester, const Duration(milliseconds: 600));
  return true;
}

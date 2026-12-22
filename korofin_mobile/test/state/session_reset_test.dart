// Prueba que al terminar la sesión (logout, sesión expirada, cambio de usuario)
// los providers con datos del usuario se reinician, y que la cola offline no se
// sube bajo otra cuenta.

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:korofin_mobile/core/network/api_client.dart';
import 'package:korofin_mobile/core/network/connectivity_gateway.dart';
import 'package:korofin_mobile/core/providers.dart';
import 'package:korofin_mobile/core/storage/offline_queue_store.dart';
import 'package:korofin_mobile/core/storage/session_store.dart';
import 'package:korofin_mobile/data/repositories/auth_repository.dart';
import 'package:korofin_mobile/data/repositories/debt_repository.dart';
import 'package:korofin_mobile/models/auth_session.dart';
import 'package:korofin_mobile/models/debt.dart';
import 'package:korofin_mobile/models/movement.dart';
import 'package:korofin_mobile/models/page_response.dart';
import 'package:korofin_mobile/models/user.dart';
import 'package:korofin_mobile/state/auth/auth_controller.dart';
import 'package:korofin_mobile/state/auth/auth_state.dart';
import 'package:korofin_mobile/state/debts/debts_controller.dart';
import 'package:korofin_mobile/state/session/session_data_providers.dart';

import '../support/capturing_adapter.dart';

User _user(int id) => User(
      id: id,
      name: 'U$id',
      email: 'u$id@korofin.local',
      theme: 'SYSTEM',
      currency: 'COP',
      language: 'ES',
    );

/// Login/refresh devuelven el usuario [currentUserId]; así un test puede simular
/// que otra persona entra al mismo teléfono.
class _FakeAuthRepository implements AuthRepository {
  int currentUserId = 1;

  AuthSession _session() => AuthSession(
        accessToken: 'A$currentUserId',
        refreshToken: 'R$currentUserId',
        expiresIn: 900,
        user: _user(currentUserId),
      );

  @override
  Future<AuthSession> login({
    required String email,
    required String password,
  }) async =>
      _session();

  @override
  Future<AuthSession> register({
    required String name,
    required String email,
    required String password,
  }) async =>
      _session();

  @override
  Future<AuthSession> refresh(String refreshToken) async => _session();

  @override
  Future<void> logout(String refreshToken) async {}
}

/// Cuenta cuántas veces se pidió la lista: un provider que conserva datos en
/// memoria no vuelve a llamarla.
class _CountingDebtRepository implements DebtRepository {
  int listCalls = 0;

  @override
  Future<PageResponse<Debt>> list({int page = 0, int size = 20}) async {
    listCalls++;
    return PageResponse<Debt>(
      content: <Debt>[
        Debt(id: listCalls, name: 'D', totalAmount: 10, remainingAmount: 10),
      ],
      page: 0,
      totalElements: 1,
      totalPages: 1,
      isLast: true,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Harness {
  _Harness(this.container, this.auth, this.debts, this.store, this.queue);

  final ProviderContainer container;
  final _FakeAuthRepository auth;
  final _CountingDebtRepository debts;
  final InMemorySessionStore store;
  final InMemoryOfflineQueueStore queue;

  AuthController get controller =>
      container.read(authControllerProvider.notifier);
}

Future<_Harness> _signedIn() async {
  final auth = _FakeAuthRepository();
  final debts = _CountingDebtRepository();
  final store = InMemorySessionStore()..saveRefreshToken('R1');
  final queue = InMemoryOfflineQueueStore();
  final container = ProviderContainer(overrides: <Override>[
    sessionStoreProvider.overrideWithValue(store),
    offlineQueueStoreProvider.overrideWithValue(queue),
    authRepositoryProvider.overrideWithValue(auth),
    debtRepositoryProvider.overrideWithValue(debts),
    connectivityGatewayProvider
        .overrideWithValue(FakeConnectivityGateway(connected: false)),
    apiClientProvider.overrideWithValue(
      ApiClient(
        readAccessToken: () => null,
        dio: Dio()
          ..httpClientAdapter =
              CapturingAdapter(body: <String, dynamic>{'status': 'UP'}),
      ),
    ),
  ]);
  addTearDown(container.dispose);
  await container.read(authControllerProvider.notifier).ready;
  return _Harness(container, auth, debts, store, queue);
}

void main() {
  group('providers con datos del usuario', () {
    test('tras logout se reinician: no conservan datos del usuario anterior',
        () async {
      final h = await _signedIn();
      await h.container.read(debtsProvider.future);
      expect(h.debts.listCalls, 1);

      await h.controller.logout();

      // Al releer, el provider debe volver a pedir los datos (no servir la
      // lista cacheada del usuario anterior).
      await h.container.read(debtsProvider.future);
      expect(h.debts.listCalls, 2);
    });

    test('con la sesión expirada se reinician igual', () async {
      final h = await _signedIn();
      await h.container.read(debtsProvider.future);

      h.container.read(apiClientProvider).onSessionExpired!();

      expect(h.container.read(authControllerProvider).status,
          AuthStatus.unauthenticated);
      await h.container.read(debtsProvider.future);
      expect(h.debts.listCalls, 2);
    });

    test('si entra otro usuario sin pasar por logout, se reinician', () async {
      final h = await _signedIn();
      await h.container.read(debtsProvider.future);

      h.auth.currentUserId = 2;
      await h.controller.login(email: 'u2@korofin.local', password: 'x');

      await h.container.read(debtsProvider.future);
      expect(h.debts.listCalls, 2);
    });

    test('editar el perfil (mismo usuario) no reinicia los datos', () async {
      final h = await _signedIn();
      await h.container.read(debtsProvider.future);

      h.controller.applyUser(_user(1));

      await h.container.read(debtsProvider.future);
      expect(h.debts.listCalls, 1);
    });

  });

  test(
      'guarda contra olvidos: todo provider declarado en lib/state está '
      'registrado como dato de sesión o excluido con motivo', () {
    // Quien añada un provider con datos por usuario y no lo registre en
    // `sessionDataProviders` rompe este test.
    final RegExp declaration = RegExp(r'^final\s+(\w+Provider)\b', multiLine: true);
    final Set<String> declared = <String>{};
    for (final FileSystemEntity entity
        in Directory('lib/state').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      for (final Match match in declaration.allMatches(entity.readAsStringSync())) {
        declared.add(match.group(1)!);
      }
    }
    expect(declared, isNotEmpty);

    final Set<String> known = <String>{
      ...sessionDataProviders.keys,
      ...sessionIndependentProviders.keys,
    };
    expect(declared.difference(known), isEmpty,
        reason: 'Providers sin clasificar: regístralos en '
            'lib/state/session/session_data_providers.dart');
    expect(known.difference(declared), isEmpty,
        reason: 'Entradas del registro que ya no existen');
    expect(
      sessionDataProviders.keys.toSet().intersection(
          sessionIndependentProviders.keys.toSet()),
      isEmpty,
    );
  });

  group('cola offline entre usuarios', () {
    Future<void> enqueueFor(_Harness h, int userId) => h.queue.enqueue(
          userId: userId,
          type: MovementType.expense,
          draft: MovementDraft(amount: 1000, date: DateTime(2026, 9, 1)),
          createdAt: DateTime(2026, 9, 1),
        );

    test('el logout manual vacía la cola', () async {
      final h = await _signedIn();
      await enqueueFor(h, 1);

      await h.controller.logout();

      expect(await h.queue.pendingFor(1), isEmpty);
    });

    test('la sesión expirada conserva la cola', () async {
      final h = await _signedIn();
      await enqueueFor(h, 1);

      h.container.read(apiClientProvider).onSessionExpired!();

      expect(await h.queue.pendingFor(1), hasLength(1));
    });

    test('si tras expirar entra el mismo usuario, la cola se conserva',
        () async {
      final h = await _signedIn();
      await enqueueFor(h, 1);
      h.container.read(apiClientProvider).onSessionExpired!();

      await h.controller.login(email: 'u1@korofin.local', password: 'x');

      expect(await h.queue.pendingFor(1), hasLength(1));
    });

    test('si tras expirar entra otro usuario, la cola del anterior se vacía',
        () async {
      final h = await _signedIn();
      await enqueueFor(h, 1);
      h.container.read(apiClientProvider).onSessionExpired!();

      h.auth.currentUserId = 2;
      await h.controller.login(email: 'u2@korofin.local', password: 'x');

      expect(await h.queue.pendingFor(1), isEmpty);
      expect(await h.queue.pendingFor(2), isEmpty);
    });

    test('un registro nuevo también descarta pendientes ajenos', () async {
      final h = await _signedIn();
      await enqueueFor(h, 1);
      h.container.read(apiClientProvider).onSessionExpired!();

      h.auth.currentUserId = 3;
      await h.controller
          .register(name: 'U3', email: 'u3@korofin.local', password: 'x');

      expect(await h.queue.pendingFor(1), isEmpty);
    });

    test('al arrancar con otro dueño en la cola, se descarta', () async {
      // Bootstrap: refresh token del usuario 1 pero la cola es de otro.
      final h = await _signedIn();
      await enqueueFor(h, 9);

      h.container.invalidate(authControllerProvider);
      // El Notifier se reutiliza entre rebuilds, así que `ready` ya está
      // completo: se espera a que el nuevo bootstrap resuelva el estado.
      while (h.container.read(authControllerProvider).status ==
          AuthStatus.unknown) {
        await Future<void>.delayed(Duration.zero);
      }

      expect(await h.queue.pendingFor(9), isEmpty);
    });
  });
}

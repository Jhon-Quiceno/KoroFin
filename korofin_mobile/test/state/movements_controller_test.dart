import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:korofin_mobile/core/network/api_exception.dart';
import 'package:korofin_mobile/core/providers.dart';
import 'package:korofin_mobile/core/network/connectivity_gateway.dart';
import 'package:korofin_mobile/core/storage/offline_queue_store.dart';
import 'package:korofin_mobile/data/repositories/card_repository.dart';
import 'package:korofin_mobile/data/repositories/debt_repository.dart';
import 'package:korofin_mobile/data/repositories/expense_repository.dart';
import 'package:korofin_mobile/models/credit_card.dart';
import 'package:korofin_mobile/models/debt.dart';
import 'package:korofin_mobile/state/cards/cards_controller.dart';
import 'package:korofin_mobile/state/debts/debts_controller.dart';
import 'package:korofin_mobile/data/repositories/income_repository.dart';
import 'package:korofin_mobile/data/repositories/offline_queue_repository.dart';
import 'package:korofin_mobile/models/movement.dart';
import 'package:korofin_mobile/models/page_response.dart';
import 'package:korofin_mobile/models/user.dart';
import 'package:korofin_mobile/state/auth/auth_controller.dart';
import 'package:korofin_mobile/state/auth/auth_state.dart';
import 'package:korofin_mobile/state/movements/movements_controller.dart';
import 'package:korofin_mobile/state/offline_queue/offline_queue_controller.dart';
import 'package:korofin_mobile/state/offline_queue/offline_queue_repository_provider.dart';

Movement _mv(int id) => Movement(
      id: id,
      type: MovementType.expense,
      amount: id * 100,
      date: DateTime(2026, 9, 1),
    );

/// Repo falso con dos páginas de 2 elementos.
class _FakeExpenseRepository implements ExpenseRepository {
  int createCalls = 0;

  @override
  Future<void> voidMovement(int id) async {}

  @override
  Future<PageResponse<Movement>> list({
    int page = 0,
    int size = 20,
    int? categoryId,
    DateTime? from,
    DateTime? to,
    PaymentMethod? paymentMethod,
  }) async {
    final items = page == 0
        ? <Movement>[_mv(1), _mv(2)]
        : <Movement>[_mv(3), _mv(4)];
    return PageResponse<Movement>(
      content: items,
      page: page,
      totalElements: 4,
      totalPages: 2,
      isLast: page >= 1,
    );
  }

  @override
  Future<Movement> create(MovementDraft draft) async {
    createCalls++;
    return _mv(99);
  }

  @override
  Future<Movement> update(int id, MovementDraft draft) async =>
      Movement(id: id, type: MovementType.expense, amount: 1, date: DateTime(2026, 1, 1));

  @override
  Future<void> delete(int id) async {}
}

class _UnusedIncomeRepository implements IncomeRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('no debería usarse en este test');
}

/// Repo que simula que no hay conexión al crear: devuelve la lista normalmente
/// pero falla el `create` con un error de red, que es la condición exacta que
/// tiene que disparar el encolado offline.
class _OfflineExpenseRepository extends _FakeExpenseRepository {
  @override
  Future<Movement> create(MovementDraft draft) async {
    createCalls++;
    throw const ApiException(message: 'sin conexión', isNetworkError: true);
  }
}

class _TimeoutExpenseRepository extends _FakeExpenseRepository {
  @override
  Future<Movement> create(MovementDraft draft) async {
    createCalls++;
    throw const ApiException(
        message: 'timeout', isNetworkError: true, ambiguousAfterSend: true);
  }
}

class _CountingCardRepository implements CardRepository {
  int listCalls = 0;
  int getCalls = 0;

  CreditCard get _card => const CreditCard(
        id: 5,
        name: 'Visa',
        franchise: CardFranchise.visa,
        creditLimit: 1000,
        monthlyRate: 2,
        cutoffDay: 1,
        paymentDueDay: 15,
        currentBalance: 0,
        availableCredit: 1000,
      );

  @override
  Future<PageResponse<CreditCard>> list({int page = 0, int size = 50}) async {
    listCalls++;
    return PageResponse<CreditCard>(
        content: <CreditCard>[_card],
        page: 0,
        totalElements: 1,
        totalPages: 1,
        isLast: true);
  }

  @override
  Future<CreditCard> get(int id) async {
    getCalls++;
    return _card;
  }

  @override
  Future<PageResponse<CardMovement>> movements(int cardId,
          {int page = 0, int size = 50}) async =>
      const PageResponse<CardMovement>(
          content: <CardMovement>[],
          page: 0,
          totalElements: 0,
          totalPages: 1,
          isLast: true);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _CountingDebtRepository implements DebtRepository {
  int listCalls = 0;
  int getCalls = 0;

  Debt get _debt =>
      const Debt(id: 8, name: 'Moto', totalAmount: 500, remainingAmount: 300);

  @override
  Future<PageResponse<Debt>> list({int page = 0, int size = 20}) async {
    listCalls++;
    return PageResponse<Debt>(
        content: <Debt>[_debt],
        page: 0,
        totalElements: 1,
        totalPages: 1,
        isLast: true);
  }

  @override
  Future<Debt> get(int id) async {
    getCalls++;
    return _debt;
  }

  @override
  Future<PageResponse<DebtPayment>> payments(int debtId,
          {int page = 0, int size = 50}) async =>
      const PageResponse<DebtPayment>(
          content: <DebtPayment>[],
          page: 0,
          totalElements: 0,
          totalPages: 1,
          isLast: true);

  @override
  Future<PageResponse<DebtCharge>> charges(int debtId,
          {int page = 0, int size = 50}) async =>
      const PageResponse<DebtCharge>(
          content: <DebtCharge>[],
          page: 0,
          totalElements: 0,
          totalPages: 1,
          isLast: true);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

/// Repo que falla con un error que NO es de red: debe propagarse tal cual, sin
/// encolar nada.
class _RejectingExpenseRepository extends _FakeExpenseRepository {
  @override
  Future<Movement> create(MovementDraft draft) async {
    createCalls++;
    throw const ApiException(message: 'categoría inválida', statusCode: 422);
  }
}

/// Simula una falla de almacenamiento local (no de red) al encolar.
class _ThrowingOfflineQueueStore extends InMemoryOfflineQueueStore {
  @override
  Future<int> enqueue(
          {required int userId,
          required MovementType type,
          required MovementDraft draft,
          required DateTime createdAt,
          bool needsConfirmation = false}) =>
      throw StateError('disco lleno');
}

/// Contenedor con sesión iniciada y la cola offline apuntando a un store en
/// memoria, para poder inspeccionar qué quedó encolado.
ProviderContainer _offlineContainer(
  ExpenseRepository repo,
  OfflineQueueStore store, {
  int userId = 7,
}) {
  final OfflineQueueRepository queue =
      OfflineQueueRepository(store, repo, _UnusedIncomeRepository());
  final container = ProviderContainer(overrides: <Override>[
    expenseRepositoryProvider.overrideWithValue(repo),
    incomeRepositoryProvider.overrideWithValue(_UnusedIncomeRepository()),
    offlineQueueRepositoryProvider.overrideWithValue(queue),
    connectivityGatewayProvider
        .overrideWithValue(FakeConnectivityGateway(connected: false)),
    authControllerProvider.overrideWith(() => _LoggedInAuthController(userId)),
  ]);
  addTearDown(container.dispose);
  return container;
}

/// Controller de auth ya autenticado: `add` necesita el id del usuario para
/// saber a nombre de quién encola.
class _LoggedInAuthController extends AuthController {
  _LoggedInAuthController(this.userId);

  final int userId;

  @override
  AuthState build() => AuthState(
        status: AuthStatus.authenticated,
        user: User(
          id: userId,
          name: 'Ana',
          email: 'ana@korofin.dev',
          theme: 'SYSTEM',
          currency: 'COP',
          language: 'ES',
        ),
      );
}

ProviderContainer _container(ExpenseRepository repo) {
  final container = ProviderContainer(overrides: <Override>[
    expenseRepositoryProvider.overrideWithValue(repo),
    incomeRepositoryProvider.overrideWithValue(_UnusedIncomeRepository()),
  ]);
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('build carga la primera página', () async {
    final container = _container(_FakeExpenseRepository());

    final list =
        await container.read(movementsProvider(MovementType.expense).future);

    expect(list.map((m) => m.id), <int>[1, 2]);
  });

  test('loadMore agrega la página siguiente y agota hasMore', () async {
    final container = _container(_FakeExpenseRepository());
    await container.read(movementsProvider(MovementType.expense).future);
    final notifier =
        container.read(movementsProvider(MovementType.expense).notifier);

    expect(notifier.hasMore, isTrue);
    await notifier.loadMore();

    final list =
        container.read(movementsProvider(MovementType.expense)).requireValue;
    expect(list.map((m) => m.id), <int>[1, 2, 3, 4]);
    expect(notifier.hasMore, isFalse);
  });

  test('add antepone el movimiento creado', () async {
    final repo = _FakeExpenseRepository();
    final container = _container(repo);
    await container.read(movementsProvider(MovementType.expense).future);

    await container
        .read(movementsProvider(MovementType.expense).notifier)
        .add(MovementDraft(amount: 1, date: DateTime(2026, 1, 1)));

    final list =
        container.read(movementsProvider(MovementType.expense)).requireValue;
    expect(list.first.id, 99);
    expect(repo.createCalls, 1);
  });

  group('invalidaciones al crear un gasto enlazado', () {
    late _CountingCardRepository cards;
    late _CountingDebtRepository debts;
    late ProviderContainer container;

    setUp(() async {
      cards = _CountingCardRepository();
      debts = _CountingDebtRepository();
      container = ProviderContainer(overrides: <Override>[
        expenseRepositoryProvider.overrideWithValue(_FakeExpenseRepository()),
        incomeRepositoryProvider.overrideWithValue(_UnusedIncomeRepository()),
        cardRepositoryProvider.overrideWithValue(cards),
        debtRepositoryProvider.overrideWithValue(debts),
      ]);
      addTearDown(container.dispose);
      await container.read(movementsProvider(MovementType.expense).future);
      await container.read(cardsProvider.future);
      await container.read(debtsProvider.future);
      await container.read(cardDetailProvider(5).future);
      await container.read(debtDetailProvider(8).future);
    });

    Future<void> addDraft(MovementDraft draft) => container
        .read(movementsProvider(MovementType.expense).notifier)
        .add(draft);

    test('con cardId refresca tarjetas y su detalle, no deudas', () async {
      await addDraft(MovementDraft(
        amount: 10,
        date: DateTime(2026, 9, 1),
        paymentMethod: PaymentMethod.creditCard,
        cardId: 5,
      ));
      await container.read(cardsProvider.future);
      await container.read(cardDetailProvider(5).future);
      await container.read(debtsProvider.future);

      expect(cards.listCalls, 2);
      expect(cards.getCalls, 2);
      expect(debts.listCalls, 1);
      expect(debts.getCalls, 1);
    });

    test('con debtId refresca deudas y su detalle, no tarjetas', () async {
      await addDraft(MovementDraft(
        amount: 10,
        date: DateTime(2026, 9, 1),
        debtId: 8,
      ));
      await container.read(debtsProvider.future);
      await container.read(debtDetailProvider(8).future);
      await container.read(cardsProvider.future);

      expect(debts.listCalls, 2);
      expect(debts.getCalls, 2);
      expect(cards.listCalls, 1);
      expect(cards.getCalls, 1);
    });

    test('sin enlaces no toca tarjetas ni deudas', () async {
      await addDraft(MovementDraft(amount: 10, date: DateTime(2026, 9, 1)));
      await container.read(cardsProvider.future);
      await container.read(debtsProvider.future);

      expect(cards.listCalls, 1);
      expect(debts.listCalls, 1);
    });
  });

  test(
      'un timeout tras enviar no se reenvía solo: pudo haber movido el saldo',
      () async {
    final store = InMemoryOfflineQueueStore();
    final repo = _TimeoutExpenseRepository();
    final container = _offlineContainer(repo, store);
    await container.read(movementsProvider(MovementType.expense).future);

    final AddOutcome outcome = await container
        .read(movementsProvider(MovementType.expense).notifier)
        .add(MovementDraft(
            amount: 100, date: DateTime(2026, 9, 1), accountId: 4));

    expect(outcome, AddOutcome.unconfirmed);
    expect((await store.pendingFor(7)).single.needsConfirmation, isTrue);

    await container.read(offlineQueueRepositoryProvider).sync(7);
    expect(repo.createCalls, 1);

    // Si el usuario ve que ya estaba guardado, lo descarta sin reenviarlo.
    await container
        .read(offlineQueueControllerProvider.notifier)
        .discardRetained();
    expect(await store.pendingFor(7), isEmpty);
    expect(repo.createCalls, 1);
    expect(container.read(offlineQueueControllerProvider).hasPending, isFalse);
  });

  test('descartar lo retenido no toca lo que se sincroniza solo', () async {
    final store = InMemoryOfflineQueueStore();
    Future<int> enqueue({bool held = false}) => store.enqueue(
          userId: 7,
          type: MovementType.expense,
          draft: MovementDraft(amount: 1, date: DateTime(2026, 9, 1)),
          createdAt: DateTime(2026, 9, 1),
          needsConfirmation: held,
        );
    final int waiting = await enqueue();
    await enqueue(held: true);
    await store.markFailed(await enqueue(), 'Saldo insuficiente');
    final container = _offlineContainer(_OfflineExpenseRepository(), store);

    await container.read(offlineQueueRepositoryProvider).discardRetained(7);

    expect((await store.pendingFor(7)).single.id, waiting);
  });

  test('add encola el borrador enlazado con cardId, cuotas y debtId',
      () async {
    final store = InMemoryOfflineQueueStore();
    final container = _offlineContainer(_OfflineExpenseRepository(), store);
    await container.read(movementsProvider(MovementType.expense).future);
    final notifier =
        container.read(movementsProvider(MovementType.expense).notifier);

    await notifier.add(MovementDraft(
      amount: 100,
      date: DateTime(2026, 9, 1),
      paymentMethod: PaymentMethod.creditCard,
      cardId: 2,
      installmentCount: 3,
    ));
    await notifier.add(MovementDraft(
      amount: 50,
      date: DateTime(2026, 9, 1),
      debtId: 4,
    ));

    final pending = await store.pendingFor(7);
    expect(pending[0].draft.cardId, 2);
    expect(pending[0].draft.installmentCount, 3);
    expect(pending[1].draft.debtId, 4);
  });

  test('remove saca el movimiento de la lista', () async {
    final container = _container(_FakeExpenseRepository());
    await container.read(movementsProvider(MovementType.expense).future);

    await container
        .read(movementsProvider(MovementType.expense).notifier)
        .remove(1);

    final list =
        container.read(movementsProvider(MovementType.expense)).requireValue;
    expect(list.any((m) => m.id == 1), isFalse);
  });

  test('add encola el movimiento cuando falla por falta de conexión', () async {
    final store = InMemoryOfflineQueueStore();
    final repo = _OfflineExpenseRepository();
    final container = _offlineContainer(repo, store);
    await container.read(movementsProvider(MovementType.expense).future);

    final AddOutcome outcome = await container
        .read(movementsProvider(MovementType.expense).notifier)
        .add(MovementDraft(amount: 2500, date: DateTime(2026, 9, 1)));

    expect(outcome, AddOutcome.queued);
    final pending = await store.pendingFor(7);
    expect(pending, hasLength(1));
    expect(pending.single.draft.amount, 2500);
    expect(pending.single.type, MovementType.expense);
  });

  test('lo encolado queda a nombre del usuario de la sesión, no de otro',
      () async {
    final store = InMemoryOfflineQueueStore();
    final container = _offlineContainer(_OfflineExpenseRepository(), store,
        userId: 7);
    await container.read(movementsProvider(MovementType.expense).future);

    await container
        .read(movementsProvider(MovementType.expense).notifier)
        .add(MovementDraft(amount: 900, date: DateTime(2026, 9, 1)));

    // El scoping es la garantía de que otro usuario que entre en el mismo
    // dispositivo no herede ni sincronice movimientos ajenos.
    expect(await store.pendingFor(7), hasLength(1));
    expect(await store.pendingFor(8), isEmpty);
  });

  test('un error que no es de red se propaga y no encola nada', () async {
    final store = InMemoryOfflineQueueStore();
    final container = _offlineContainer(_RejectingExpenseRepository(), store);
    await container.read(movementsProvider(MovementType.expense).future);

    await expectLater(
      container
          .read(movementsProvider(MovementType.expense).notifier)
          .add(MovementDraft(amount: 100, date: DateTime(2026, 9, 1))),
      throwsA(isA<ApiException>()),
    );
    expect(await store.pendingFor(7), isEmpty);
  });

  test(
      'si falla hasta el encolado local, se propaga el error de red '
      'original en vez del de almacenamiento',
      () async {
    final container =
        _offlineContainer(_OfflineExpenseRepository(), _ThrowingOfflineQueueStore());
    await container.read(movementsProvider(MovementType.expense).future);

    await expectLater(
      container
          .read(movementsProvider(MovementType.expense).notifier)
          .add(MovementDraft(amount: 100, date: DateTime(2026, 9, 1))),
      throwsA(isA<ApiException>()),
    );
  });
}

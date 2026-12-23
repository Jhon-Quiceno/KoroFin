// Corre la cola offline contra SQLite real (vía sqflite_common_ffi) en vez de
// un fake en memoria: la persistencia real -sobrevivir a que maten la app- es
// justamente lo que un fake en memoria no puede probar.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:korofin_mobile/core/storage/offline_queue_store.dart';
import 'package:korofin_mobile/models/movement.dart';
import 'package:korofin_mobile/models/queued_movement.dart';
import 'package:path/path.dart' show join;
import 'package:sqflite_common_ffi/sqflite_common_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late String dbPath;

  setUp(() {
    dbPath = join(
      Directory.systemTemp.path,
      'korofin_offline_queue_test_${DateTime.now().microsecondsSinceEpoch}.db',
    );
  });

  final List<SqfliteOfflineQueueStore> openStores = <SqfliteOfflineQueueStore>[];

  // Cada store abierto se registra acá para cerrarlo al terminar el test: en
  // Windows el archivo de la base no se puede borrar mientras el proceso lo
  // tenga tomado, y varios tests abren dos instancias sobre el mismo archivo.
  SqfliteOfflineQueueStore openStore() {
    final SqfliteOfflineQueueStore store =
        SqfliteOfflineQueueStore(path: dbPath);
    openStores.add(store);
    return store;
  }

  tearDown(() async {
    for (final SqfliteOfflineQueueStore store in openStores) {
      await store.close();
    }
    openStores.clear();
    final File file = File(dbPath);
    if (file.existsSync()) file.deleteSync();
  });

  MovementDraft draftOf({int? categoryId, PaymentMethod? paymentMethod}) =>
      MovementDraft(
        amount: 15000,
        date: DateTime(2026, 9, 1),
        description: 'Almuerzo',
        categoryId: categoryId,
        paymentMethod: paymentMethod,
      );

  test('una entrada encolada sobrevive a recrear el store', () async {
    final store = openStore();
    await store.enqueue(
      userId: 1,
      type: MovementType.expense,
      draft: draftOf(categoryId: 3, paymentMethod: PaymentMethod.cash),
      createdAt: DateTime(2026, 9, 1, 10),
    );

    // Nueva instancia sobre el mismo archivo: simula que se mató el proceso y
    // se volvió a abrir la app.
    final reopened = openStore();
    final List<QueuedMovement> pending = await reopened.pendingFor(1);

    expect(pending, hasLength(1));
    expect(pending.single.draft.amount, 15000);
    expect(pending.single.draft.categoryId, 3);
    expect(pending.single.draft.paymentMethod, PaymentMethod.cash);
    expect(pending.single.userId, 1);
  });

  test('el scoping por userId aísla la cola entre usuarios', () async {
    final store = openStore();
    await store.enqueue(
      userId: 1,
      type: MovementType.expense,
      draft: draftOf(),
      createdAt: DateTime(2026, 9, 1),
    );
    await store.enqueue(
      userId: 2,
      type: MovementType.income,
      draft: draftOf(),
      createdAt: DateTime(2026, 9, 1),
    );

    final List<QueuedMovement> forUser1 = await store.pendingFor(1);
    final List<QueuedMovement> forUser2 = await store.pendingFor(2);

    expect(forUser1, hasLength(1));
    expect(forUser1.single.userId, 1);
    expect(forUser2, hasLength(1));
    expect(forUser2.single.userId, 2);
    // Ninguno ve la entrada del otro.
    expect(forUser1.any((m) => m.userId == 2), isFalse);
    expect(forUser2.any((m) => m.userId == 1), isFalse);
  });

  test('cardId, installmentCount y debtId sobreviven a recrear el store',
      () async {
    final store = openStore();
    await store.enqueue(
      userId: 1,
      type: MovementType.expense,
      draft: MovementDraft(
        amount: 500,
        date: DateTime(2026, 9, 1),
        paymentMethod: PaymentMethod.creditCard,
        cardId: 3,
        installmentCount: 12,
      ),
      createdAt: DateTime(2026, 9, 1),
    );
    await store.enqueue(
      userId: 1,
      type: MovementType.expense,
      draft: MovementDraft(
        amount: 700,
        date: DateTime(2026, 9, 1),
        paymentMethod: PaymentMethod.cash,
        debtId: 9,
      ),
      createdAt: DateTime(2026, 9, 1),
    );

    final List<QueuedMovement> pending = await openStore().pendingFor(1);

    expect(pending[0].draft.cardId, 3);
    expect(pending[0].draft.installmentCount, 12);
    expect(pending[0].draft.debtId, isNull);
    expect(pending[1].draft.debtId, 9);
    expect(pending[1].draft.cardId, isNull);
  });

  test('accountId sobrevive a recrear el store, en gasto y en ingreso',
      () async {
    final store = openStore();
    for (final MovementType type in MovementType.values) {
      await store.enqueue(
        userId: 1,
        type: type,
        draft: MovementDraft(
            amount: 500, date: DateTime(2026, 9, 1), accountId: 6),
        createdAt: DateTime(2026, 9, 1),
      );
    }

    final List<QueuedMovement> pending = await openStore().pendingFor(1);

    expect(pending.map((m) => m.draft.accountId), <int?>[6, 6]);
  });

  test('una cola v4 del teléfono migra a v5 sin perder pendientes', () async {
    // Esquema exacto que dejó instalado la versión anterior de la app.
    final Database old = await openDatabase(
      dbPath,
      version: 4,
      onCreate: (db, _) => db.execute(
        'CREATE TABLE pending_movements ('
        'id INTEGER PRIMARY KEY AUTOINCREMENT, user_id INTEGER NOT NULL, '
        'kind TEXT NOT NULL, amount REAL NOT NULL, date TEXT NOT NULL, '
        'description TEXT, category_id INTEGER, payment_method TEXT, '
        'created_at TEXT NOT NULL, attempt_count INTEGER NOT NULL DEFAULT 0, '
        'needs_confirmation INTEGER NOT NULL DEFAULT 0, '
        'already_sent INTEGER NOT NULL DEFAULT 0, card_id INTEGER, '
        'installment_count INTEGER, debt_id INTEGER, failure_message TEXT)',
      ),
    );
    await old.insert('pending_movements', <String, Object?>{
      'user_id': 1,
      'kind': 'expense',
      'amount': 900,
      'date': '2026-09-01',
      'debt_id': 9,
      'created_at': '2026-09-01T00:00:00.000',
    });
    await old.close();

    final store = openStore();
    final QueuedMovement kept = (await store.pendingFor(1)).single;
    expect(kept.draft.amount, 900);
    expect(kept.draft.debtId, 9);
    expect(kept.draft.accountId, isNull);

    await store.enqueue(
      userId: 1,
      type: MovementType.income,
      draft:
          MovementDraft(amount: 1, date: DateTime(2026, 9, 1), accountId: 6),
      createdAt: DateTime(2026, 9, 1),
    );
    expect((await store.pendingFor(1)).last.draft.accountId, 6);
  });

  test('markFailed conserva el mensaje del backend y retiene la entrada',
      () async {
    final store = openStore();
    final int id = await store.enqueue(
      userId: 1,
      type: MovementType.expense,
      draft: draftOf(),
      createdAt: DateTime(2026, 9, 1),
    );

    await store.markFailed(id, 'Cupo insuficiente');

    final QueuedMovement item = (await openStore().pendingFor(1)).single;
    expect(item.failureMessage, 'Cupo insuficiente');
    expect(item.needsConfirmation, isTrue);
    expect(item.alreadySent, isFalse);
  });

  test('un ingreso sin método de pago se reconstruye como null, no CASH',
      () async {
    final store = openStore();
    await store.enqueue(
      userId: 1,
      type: MovementType.income,
      draft: draftOf(),
      createdAt: DateTime(2026, 9, 1),
    );

    final QueuedMovement pending = (await store.pendingFor(1)).single;

    expect(pending.draft.paymentMethod, isNull);
  });

  test('pendingFor devuelve en orden FIFO (el más viejo primero)', () async {
    final store = openStore();
    final int firstId = await store.enqueue(
      userId: 1,
      type: MovementType.expense,
      draft: draftOf(),
      createdAt: DateTime(2026, 9, 1),
    );
    final int secondId = await store.enqueue(
      userId: 1,
      type: MovementType.expense,
      draft: draftOf(),
      createdAt: DateTime(2026, 9, 2),
    );

    final List<QueuedMovement> pending = await store.pendingFor(1);

    expect(pending.map((m) => m.id), <int>[firstId, secondId]);
  });

  test('remove saca la entrada de la cola', () async {
    final store = openStore();
    final int id = await store.enqueue(
      userId: 1,
      type: MovementType.expense,
      draft: draftOf(),
      createdAt: DateTime(2026, 9, 1),
    );

    await store.remove(id);

    expect(await store.pendingFor(1), isEmpty);
  });

  test('incrementAttempt suma un intento sin descartar la entrada', () async {
    final store = openStore();
    final int id = await store.enqueue(
      userId: 1,
      type: MovementType.expense,
      draft: draftOf(),
      createdAt: DateTime(2026, 9, 1),
    );

    await store.incrementAttempt(id);
    await store.incrementAttempt(id);

    final QueuedMovement pending = (await store.pendingFor(1)).single;
    expect(pending.attemptCount, 2);
  });

  test(
      'markNeedsConfirmation persiste la marca, incluso tras recrear el store',
      () async {
    final store = openStore();
    final int id = await store.enqueue(
      userId: 1,
      type: MovementType.expense,
      draft: draftOf(),
      createdAt: DateTime(2026, 9, 1),
    );
    expect((await store.pendingFor(1)).single.needsConfirmation, isFalse);

    await store.markNeedsConfirmation(id);

    final reopened = openStore();
    expect((await reopened.pendingFor(1)).single.needsConfirmation, isTrue);
  });

  test('encolar ya retenido persiste la marca', () async {
    await openStore().enqueue(
      userId: 1,
      type: MovementType.expense,
      draft: draftOf(),
      createdAt: DateTime(2026, 9, 1),
      needsConfirmation: true,
    );

    expect((await openStore().pendingFor(1)).single.needsConfirmation, isTrue);
  });

  group('limpieza entre usuarios', () {
    Future<void> enqueueFor(SqfliteOfflineQueueStore store, int userId) =>
        store.enqueue(
          userId: userId,
          type: MovementType.expense,
          draft: draftOf(),
          createdAt: DateTime(2026, 9, 1),
        );

    test('clearAll vacía la cola de todos los usuarios', () async {
      final store = openStore();
      await enqueueFor(store, 1);
      await enqueueFor(store, 2);

      await store.clearAll();

      expect(await store.pendingFor(1), isEmpty);
      expect(await store.pendingFor(2), isEmpty);
    });

    test('clearExceptUser borra lo ajeno y conserva lo del usuario', () async {
      final store = openStore();
      await enqueueFor(store, 1);
      await enqueueFor(store, 2);

      await store.clearExceptUser(1);

      expect(await store.pendingFor(1), hasLength(1));
      expect(await store.pendingFor(2), isEmpty);
    });
  });
}

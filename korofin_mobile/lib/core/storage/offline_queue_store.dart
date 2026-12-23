import 'package:path/path.dart' show join;
import 'package:sqflite/sqflite.dart';

import '../../models/movement.dart';
import '../../models/queued_movement.dart';

/// Persistencia local de la cola offline de altas de gasto/ingreso (alcance
/// acotado: solo altas, ver `OfflineQueueRepository`).
///
/// Cada fila lleva el `userId` de quien la encoló: sin este scoping, un
/// logout con movimientos todavía sin sincronizar seguido del login de otro
/// usuario en el mismo dispositivo terminaría sincronizando los movimientos
/// del primero contra la cuenta del segundo — una fuga de datos entre
/// cuentas inaceptable en una app de finanzas. [pendingFor] siempre filtra
/// por `userId`; nunca se opera sobre la cola completa entre usuarios.
///
/// Es una interfaz para poder inyectar una implementación en memoria en los
/// tests, igual que `LockStore`.
abstract interface class OfflineQueueStore {
  /// Encola un movimiento y devuelve el id local de la fila creada.
  ///
  /// Con [needsConfirmation] nace retenido: el pedido ya había salido y no se
  /// sabe si el backend lo procesó, así que no debe reenviarse solo.
  Future<int> enqueue({
    required int userId,
    required MovementType type,
    required MovementDraft draft,
    required DateTime createdAt,
    bool needsConfirmation = false,
  });

  /// Movimientos pendientes de [userId], en orden FIFO (el más viejo primero).
  Future<List<QueuedMovement>> pendingFor(int userId);

  Future<void> remove(int id);

  /// Suma un intento fallido a la entrada, sin descartarla.
  Future<void> incrementAttempt(int id);

  /// Marca la entrada para confirmación manual (ver `QueuedMovement.needsConfirmation`).
  Future<void> markNeedsConfirmation(int id);

  /// Marca que el backend ya creó el movimiento, para que un reintento
  /// manual nunca vuelva a mandarlo (ver `QueuedMovement.alreadySent`).
  Future<void> markAlreadySent(int id);

  /// El backend rechazó la entrada con 409: se conserva con su [message] para
  /// que el usuario la vea; solo un reintento manual la vuelve a mandar.
  Future<void> markFailed(int id, String message);

  /// Vacía la cola completa (cierre de sesión manual: lo no sincronizado se
  /// pierde a propósito, el usuario fue avisado).
  Future<void> clearAll();

  /// Borra las entradas que NO son de [userId]. Se corre al iniciar sesión: si
  /// la sesión anterior expiró con pendientes y entra otra persona, esos
  /// movimientos nunca deben quedar a su alcance; si es el mismo dueño, se
  /// conservan.
  Future<void> clearExceptUser(int userId);

  /// Libera los recursos del almacenamiento. Sin esto el archivo de la base
  /// queda tomado por el proceso, algo que importa tanto en los tests (que
  /// borran su archivo temporal al terminar) como en cualquier reinicio del
  /// almacenamiento en caliente.
  Future<void> close();
}

/// Implementación real sobre `sqflite`: sobrevive a que maten la app, algo
/// que una cola en memoria no puede ofrecer.
class SqfliteOfflineQueueStore implements OfflineQueueStore {
  /// [path] es inyectable para que los tests puedan apuntar a un archivo
  /// aislado (o `inMemoryDatabasePath`) en vez del path real del dispositivo.
  SqfliteOfflineQueueStore({this.path});

  final String? path;
  Database? _db;

  static const String _table = 'pending_movements';

  Future<Database> _open() async {
    final Database? existing = _db;
    if (existing != null) return existing;

    final String dbPath =
        path ?? join(await getDatabasesPath(), 'korofin_offline_queue.db');
    final Database db = await openDatabase(
      dbPath,
      version: 5,
      onCreate: (db, version) => db.execute(
        'CREATE TABLE $_table ('
        'id INTEGER PRIMARY KEY AUTOINCREMENT, '
        'user_id INTEGER NOT NULL, '
        'kind TEXT NOT NULL, '
        'amount REAL NOT NULL, '
        'date TEXT NOT NULL, '
        'description TEXT, '
        'category_id INTEGER, '
        'payment_method TEXT, '
        'created_at TEXT NOT NULL, '
        'attempt_count INTEGER NOT NULL DEFAULT 0, '
        'needs_confirmation INTEGER NOT NULL DEFAULT 0, '
        'already_sent INTEGER NOT NULL DEFAULT 0, '
        'card_id INTEGER, '
        'installment_count INTEGER, '
        'debt_id INTEGER, '
        'account_id INTEGER, '
        'failure_message TEXT'
        ')',
      ),
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
            'ALTER TABLE $_table ADD COLUMN needs_confirmation '
            'INTEGER NOT NULL DEFAULT 0',
          );
        }
        if (oldVersion < 3) {
          await db.execute(
            'ALTER TABLE $_table ADD COLUMN already_sent '
            'INTEGER NOT NULL DEFAULT 0',
          );
        }
        if (oldVersion < 4) {
          await db.execute('ALTER TABLE $_table ADD COLUMN card_id INTEGER');
          await db.execute(
              'ALTER TABLE $_table ADD COLUMN installment_count INTEGER');
          await db.execute('ALTER TABLE $_table ADD COLUMN debt_id INTEGER');
          await db
              .execute('ALTER TABLE $_table ADD COLUMN failure_message TEXT');
        }
        if (oldVersion < 5) {
          await db.execute('ALTER TABLE $_table ADD COLUMN account_id INTEGER');
        }
      },
    );
    _db = db;
    return db;
  }

  @override
  Future<int> enqueue({
    required int userId,
    required MovementType type,
    required MovementDraft draft,
    required DateTime createdAt,
    bool needsConfirmation = false,
  }) async {
    final Database db = await _open();
    return db.insert(_table, <String, Object?>{
      'user_id': userId,
      'kind': type.name,
      'amount': draft.amount,
      'date': MovementDraft.isoDate(draft.date),
      'description': draft.description,
      'category_id': draft.categoryId,
      'payment_method': draft.paymentMethod?.wire,
      'card_id': draft.cardId,
      'installment_count': draft.installmentCount,
      'debt_id': draft.debtId,
      'account_id': draft.accountId,
      'created_at': createdAt.toIso8601String(),
      'attempt_count': 0,
      'needs_confirmation': needsConfirmation ? 1 : 0,
    });
  }

  @override
  Future<List<QueuedMovement>> pendingFor(int userId) async {
    final Database db = await _open();
    final List<Map<String, Object?>> rows = await db.query(
      _table,
      where: 'user_id = ?',
      whereArgs: <Object?>[userId],
      orderBy: 'id ASC',
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  @override
  Future<void> remove(int id) async {
    final Database db = await _open();
    await db.delete(_table, where: 'id = ?', whereArgs: <Object?>[id]);
  }

  @override
  Future<void> incrementAttempt(int id) async {
    final Database db = await _open();
    await db.rawUpdate(
      'UPDATE $_table SET attempt_count = attempt_count + 1 WHERE id = ?',
      <Object?>[id],
    );
  }

  @override
  Future<void> markNeedsConfirmation(int id) async {
    final Database db = await _open();
    await db.rawUpdate(
      'UPDATE $_table SET needs_confirmation = 1 WHERE id = ?',
      <Object?>[id],
    );
  }

  @override
  Future<void> markAlreadySent(int id) async {
    final Database db = await _open();
    await db.rawUpdate(
      'UPDATE $_table SET needs_confirmation = 1, already_sent = 1 WHERE id = ?',
      <Object?>[id],
    );
  }

  @override
  Future<void> markFailed(int id, String message) async {
    final Database db = await _open();
    await db.rawUpdate(
      'UPDATE $_table SET needs_confirmation = 1, already_sent = 0, '
      'failure_message = ? WHERE id = ?',
      <Object?>[message, id],
    );
  }

  @override
  Future<void> clearAll() async {
    final Database db = await _open();
    await db.delete(_table);
  }

  @override
  Future<void> clearExceptUser(int userId) async {
    final Database db = await _open();
    await db.delete(_table, where: 'user_id != ?', whereArgs: <Object?>[userId]);
  }

  @override
  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  QueuedMovement _fromRow(Map<String, Object?> row) {
    final String? paymentMethodWire = row['payment_method'] as String?;
    return QueuedMovement(
      id: row['id']! as int,
      userId: row['user_id']! as int,
      type: MovementType.values.byName(row['kind']! as String),
      needsConfirmation: (row['needs_confirmation']! as int) != 0,
      alreadySent: (row['already_sent']! as int) != 0,
      draft: MovementDraft(
        amount: (row['amount']! as num).toDouble(),
        date: DateTime.parse(row['date']! as String),
        description: row['description'] as String?,
        categoryId: row['category_id'] as int?,
        // `PaymentMethod.fromWire(null)` cae a CASH por defecto (pensado para
        // el formulario, que siempre necesita un valor seleccionado); acá un
        // ingreso sin método de pago debe seguir siendo `null`, no CASH.
        paymentMethod:
            paymentMethodWire == null ? null : PaymentMethod.fromWire(paymentMethodWire),
        cardId: row['card_id'] as int?,
        installmentCount: row['installment_count'] as int?,
        debtId: row['debt_id'] as int?,
        accountId: row['account_id'] as int?,
      ),
      failureMessage: row['failure_message'] as String?,
      createdAt: DateTime.parse(row['created_at']! as String),
      attemptCount: row['attempt_count']! as int,
    );
  }
}

/// Implementación en memoria para tests y previews.
class InMemoryOfflineQueueStore implements OfflineQueueStore {
  final List<QueuedMovement> _rows = <QueuedMovement>[];
  int _nextId = 1;

  @override
  Future<int> enqueue({
    required int userId,
    required MovementType type,
    required MovementDraft draft,
    required DateTime createdAt,
    bool needsConfirmation = false,
  }) async {
    final int id = _nextId++;
    _rows.add(QueuedMovement(
      id: id,
      userId: userId,
      type: type,
      draft: draft,
      createdAt: createdAt,
      needsConfirmation: needsConfirmation,
    ));
    return id;
  }

  @override
  Future<List<QueuedMovement>> pendingFor(int userId) async =>
      // Ya quedan en orden FIFO: se insertan en orden y nunca se reordenan.
      _rows.where((row) => row.userId == userId).toList(growable: false);

  @override
  Future<void> remove(int id) async {
    _rows.removeWhere((row) => row.id == id);
  }

  @override
  Future<void> incrementAttempt(int id) async {
    final int index = _rows.indexWhere((row) => row.id == id);
    if (index == -1) return;
    _rows[index] = _rows[index].withAttempt(_rows[index].attemptCount + 1);
  }

  @override
  Future<void> markNeedsConfirmation(int id) async {
    final int index = _rows.indexWhere((row) => row.id == id);
    if (index == -1) return;
    _rows[index] = _rows[index].withNeedsConfirmation(true);
  }

  @override
  Future<void> markAlreadySent(int id) async {
    final int index = _rows.indexWhere((row) => row.id == id);
    if (index == -1) return;
    _rows[index] = _rows[index].withNeedsConfirmation(true, alreadySent: true);
  }

  @override
  Future<void> markFailed(int id, String message) async {
    final int index = _rows.indexWhere((row) => row.id == id);
    if (index == -1) return;
    _rows[index] = _rows[index].withFailure(message);
  }

  @override
  Future<void> clearAll() async => _rows.clear();

  @override
  Future<void> clearExceptUser(int userId) async =>
      _rows.removeWhere((row) => row.userId != userId);

  @override
  Future<void> close() async {
    // No hay recursos externos que liberar: la cola vive en memoria.
  }
}

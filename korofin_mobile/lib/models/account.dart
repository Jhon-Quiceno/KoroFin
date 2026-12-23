/// Tipo de cuenta. En el backend es el enum `AccountType`.
enum AccountType {
  cash('CASH', 'Efectivo'),
  bank('BANK', 'Cuenta bancaria'),
  debitCard('DEBIT_CARD', 'Tarjeta débito'),
  savings('SAVINGS', 'Ahorro');

  const AccountType(this.wire, this.label);

  final String wire;
  final String label;

  static AccountType fromWire(String value) =>
      AccountType.values.firstWhere((t) => t.wire == value);
}

/// Un lugar donde hay dinero: efectivo, banco, tarjeta débito o ahorro
/// (`AccountResponse`). El saldo solo lo mueve el backend, asiento por asiento.
class Account {
  const Account({
    required this.id,
    required this.name,
    required this.type,
    required this.currentBalance,
    this.bank,
    this.lastFour,
    this.targetAmount,
    this.targetDate,
    this.archived = false,
  });

  final int id;
  final String name;
  final AccountType type;
  final double currentBalance;
  final String? bank;
  final String? lastFour;

  /// Meta de ahorro: solo existe en cuentas de tipo [AccountType.savings].
  final double? targetAmount;
  final DateTime? targetDate;
  final bool archived;

  /// Avance hacia la meta entre 0 y 1, o `null` si no hay meta.
  double? get progress {
    final double? target = targetAmount;
    if (target == null || target <= 0) return null;
    return (currentBalance / target).clamp(0.0, 1.0).toDouble();
  }

  factory Account.fromJson(Map<String, dynamic> json) => Account(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String,
        type: AccountType.fromWire(json['type'] as String),
        currentBalance: (json['currentBalance'] as num).toDouble(),
        bank: json['bank'] as String?,
        lastFour: json['lastFour'] as String?,
        targetAmount: (json['targetAmount'] as num?)?.toDouble(),
        targetDate: json['targetDate'] == null
            ? null
            : DateTime.parse(json['targetDate'] as String),
        archived: json['archived'] as bool? ?? false,
      );
}

/// Tipo de asiento del libro de una cuenta. Un valor desconocido falla a
/// propósito: adivinar el signo de un movimiento de dinero sería peor.
enum AccountMovementType {
  deposit('DEPOSIT', 'Ingreso', isCredit: true),
  withdrawal('WITHDRAWAL', 'Gasto', isCredit: false),
  transferIn('TRANSFER_IN', 'Traspaso recibido', isCredit: true),
  transferOut('TRANSFER_OUT', 'Traspaso enviado', isCredit: false),
  adjustmentIn('ADJUSTMENT_IN', 'Ajuste a favor', isCredit: true),
  adjustmentOut('ADJUSTMENT_OUT', 'Ajuste en contra', isCredit: false),
  reversalIn('REVERSAL_IN', 'Gasto anulado', isCredit: true),
  reversalOut('REVERSAL_OUT', 'Ingreso anulado', isCredit: false);

  const AccountMovementType(this.wire, this.label, {required this.isCredit});

  final String wire;
  final String label;

  /// `true` si suma al saldo de la cuenta.
  final bool isCredit;

  static AccountMovementType fromWire(String value) =>
      AccountMovementType.values.firstWhere((t) => t.wire == value);
}

/// Asiento del libro (`AccountMovementResponse`). `amount` siempre es positivo:
/// el signo lo da [AccountMovementType.isCredit].
class AccountMovement {
  const AccountMovement({
    required this.id,
    required this.type,
    required this.amount,
    required this.date,
    this.description,
  });

  final int id;
  final AccountMovementType type;
  final double amount;
  final DateTime date;
  final String? description;

  factory AccountMovement.fromJson(Map<String, dynamic> json) =>
      AccountMovement(
        id: (json['id'] as num).toInt(),
        type: AccountMovementType.fromWire(json['type'] as String),
        amount: (json['amount'] as num).toDouble(),
        date: DateTime.parse(json['date'] as String),
        description: json['description'] as String?,
      );
}

import 'package:flutter_test/flutter_test.dart';
import 'package:korofin_mobile/models/movement.dart';

void main() {
  test('fromExpenseJson mapea todos los campos, incluido el método de pago', () {
    final m = Movement.fromExpenseJson(<String, dynamic>{
      'id': 5,
      'amount': 12345.67,
      'description': 'Almuerzo',
      'date': '2026-09-03',
      'paymentMethod': 'DEBIT_CARD',
      'categoryId': 2,
      'categoryName': 'Comida',
    });

    expect(m.type, MovementType.expense);
    expect(m.amount, 12345.67);
    expect(m.date, DateTime(2026, 9, 3));
    expect(m.paymentMethod, PaymentMethod.debitCard);
    expect(m.categoryName, 'Comida');
    expect(m.title, 'Almuerzo');
  });

  test('fromIncomeJson no trae método de pago y el title cae a la categoría',
      () {
    final m = Movement.fromIncomeJson(<String, dynamic>{
      'id': 8,
      'amount': 3000000,
      'description': null,
      'date': '2026-09-01',
      'categoryId': 9,
      'categoryName': 'Salario',
    });

    expect(m.type, MovementType.income);
    expect(m.paymentMethod, isNull);
    expect(m.title, 'Salario');
  });

  test('toExpenseJson: fecha ISO, descripción omitida si vacía, método por defecto',
      () {
    final draft = MovementDraft(amount: 100, date: DateTime(2026, 1, 5));
    final json = draft.toExpenseJson();

    expect(json['date'], '2026-01-05');
    expect(json.containsKey('description'), isFalse);
    expect(json['paymentMethod'], 'CASH');
    expect(json.containsKey('categoryId'), isFalse);
  });

  test('toExpenseJson envía cardId e installmentCount solo si existen', () {
    final json = MovementDraft(
      amount: 900,
      date: DateTime(2026, 3, 1),
      paymentMethod: PaymentMethod.creditCard,
      cardId: 4,
      installmentCount: 6,
    ).toExpenseJson();

    expect(json['cardId'], 4);
    expect(json['installmentCount'], 6);
    expect(json.containsKey('debtId'), isFalse);
  });

  test('toExpenseJson envía debtId y omite los campos de tarjeta', () {
    final json = MovementDraft(
      amount: 900,
      date: DateTime(2026, 3, 1),
      paymentMethod: PaymentMethod.cash,
      debtId: 8,
    ).toExpenseJson();

    expect(json['debtId'], 8);
    expect(json.containsKey('cardId'), isFalse);
    expect(json.containsKey('installmentCount'), isFalse);
  });

  test('fromExpenseJson parsea debtPaymentId y cardMovementId', () {
    final base = <String, dynamic>{
      'id': 1,
      'amount': 10,
      'date': '2026-09-03',
      'paymentMethod': 'CASH',
    };
    final plain = Movement.fromExpenseJson(base);
    expect(plain.isLinked, isFalse);
    expect(plain.debtPaymentId, isNull);

    final debt = Movement.fromExpenseJson({...base, 'debtPaymentId': 12});
    expect(debt.debtPaymentId, 12);
    expect(debt.isLinked, isTrue);

    final card = Movement.fromExpenseJson({...base, 'cardMovementId': 30});
    expect(card.cardMovementId, 30);
    expect(card.isLinked, isTrue);
  });

  test('toIncomeJson incluye categoryId y descripción cuando están', () {
    final draft = MovementDraft(
      amount: 50,
      date: DateTime(2026, 2, 10),
      description: 'Devolución',
      categoryId: 4,
    );
    final json = draft.toIncomeJson();

    expect(json['description'], 'Devolución');
    expect(json['categoryId'], 4);
    expect(json.containsKey('paymentMethod'), isFalse);
  });
}

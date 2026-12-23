import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:korofin_mobile/core/network/api_client.dart';
import 'package:korofin_mobile/data/repositories/account_repository.dart';
import 'package:korofin_mobile/models/account.dart';
import 'package:korofin_mobile/models/movement.dart';

import '../support/capturing_adapter.dart';

Map<String, dynamic> _json() => <String, dynamic>{
      'id': 3,
      'name': 'Viaje',
      'type': 'SAVINGS',
      'bank': 'Nu',
      'lastFour': '1234',
      'currentBalance': 50000.5,
      'targetAmount': 200002,
      'targetDate': '2027-06-30',
      'archived': true,
      'createdAt': '2026-12-01T00:00:00Z',
    };

AccountRepository _repo(CapturingAdapter a) => AccountRepository(
    ApiClient(readAccessToken: () => 't', dio: Dio()..httpClientAdapter = a));

void main() {
  group('modelo Account', () {
    test('fromJson lee todos los campos y calcula el avance', () {
      final Account a = Account.fromJson(_json());
      expect(a.type, AccountType.savings);
      expect(a.currentBalance, 50000.5);
      expect(a.lastFour, '1234');
      expect(a.targetDate, DateTime(2027, 6, 30));
      expect(a.archived, isTrue);
      expect(a.progress, closeTo(0.25, 0.0001));
    });

    test('sin meta no hay avance, y pasada la meta se queda en 1', () {
      const Account sinMeta = Account(
          id: 1, name: 'x', type: AccountType.cash, currentBalance: 10);
      const Account pasada = Account(
          id: 1,
          name: 'x',
          type: AccountType.savings,
          currentBalance: 300,
          targetAmount: 100);
      expect(sinMeta.progress, isNull);
      expect(pasada.progress, 1);
    });

    test('cada tipo de asiento conoce su signo', () {
      bool credit(String wire) => AccountMovementType.fromWire(wire).isCredit;
      expect(credit('DEPOSIT'), isTrue);
      expect(credit('TRANSFER_IN'), isTrue);
      expect(credit('ADJUSTMENT_IN'), isTrue);
      expect(credit('WITHDRAWAL'), isFalse);
      expect(credit('TRANSFER_OUT'), isFalse);
      expect(credit('ADJUSTMENT_OUT'), isFalse);
      expect(credit('REVERSAL_IN'), isTrue);
      expect(credit('REVERSAL_OUT'), isFalse);
    });
  });

  group('AccountRepository', () {
    test('list pide también las archivadas', () async {
      final a = CapturingAdapter(body: <String, dynamic>{
        'content': <Object>[_json()],
        'last': true,
      });
      final page = await _repo(a).list();
      expect(a.lastRequest.path, '/api/accounts');
      expect(a.lastRequest.queryParameters['includeArchived'], true);
      expect(page.content.single.id, 3);
    });

    test('create manda el saldo inicial y omite lo que no aplica', () async {
      final a = CapturingAdapter(status: 201, body: _json());
      await _repo(a).create(
          name: 'Billetera', type: AccountType.cash, initialBalance: 1000);
      expect(a.lastRequest.data, <String, dynamic>{
        'name': 'Billetera',
        'type': 'CASH',
        'initialBalance': 1000,
      });
    });

    test('update no manda tipo ni saldo', () async {
      final a = CapturingAdapter(body: _json());
      await _repo(a).update(3,
          name: 'Viaje', targetAmount: 5, targetDate: DateTime(2027, 1, 2));
      expect(a.lastRequest.method, 'PUT');
      expect(a.lastRequest.path, '/api/accounts/3');
      expect(a.lastRequest.data, <String, dynamic>{
        'name': 'Viaje',
        'targetAmount': 5,
        'targetDate': '2027-01-02',
      });
    });

    test('adjust traduce sumar/restar al tipo de ajuste', () async {
      final a = CapturingAdapter(status: 201);
      final AccountRepository repo = _repo(a);
      await repo.adjust(3,
          credit: true, amount: 5, date: DateTime(2026, 12, 1), note: 'n');
      expect(a.lastRequest.path, '/api/accounts/3/adjustments');
      expect(a.lastRequest.data, <String, dynamic>{
        'type': 'ADJUSTMENT_IN',
        'amount': 5,
        'date': '2026-12-01',
        'note': 'n',
      });
      await repo.adjust(3,
          credit: false, amount: 5, date: DateTime(2026, 12, 1), note: 'n');
      expect((a.lastRequest.data as Map)['type'], 'ADJUSTMENT_OUT');
    });

    test('transfer manda origen, destino, monto y fecha', () async {
      final a = CapturingAdapter(status: 201);
      await _repo(a).transfer(
          fromAccountId: 1,
          toAccountId: 2,
          amount: 700,
          date: DateTime(2026, 12, 5));
      expect(a.lastRequest.path, '/api/accounts/transfers');
      expect(a.lastRequest.data, <String, dynamic>{
        'fromAccountId': 1,
        'toAccountId': 2,
        'amount': 700,
        'date': '2026-12-05',
      });
    });
  });

  group('enlace de movimientos con una cuenta', () {
    test('gasto e ingreso leen accountMovementId y quedan enlazados', () {
      final Map<String, dynamic> json = <String, dynamic>{
        'id': 1,
        'amount': 10,
        'date': '2026-12-01',
        'accountMovementId': 44,
      };
      for (final Movement m in <Movement>[
        Movement.fromExpenseJson(json),
        Movement.fromIncomeJson(json),
      ]) {
        expect(m.accountMovementId, 44);
        expect(m.isLinkedToAccount, isTrue);
        expect(m.isLinked, isTrue);
      }
    });

    test('el borrador manda accountId en gasto e ingreso solo si existe', () {
      final MovementDraft con =
          MovementDraft(amount: 1, date: DateTime(2026, 12, 1), accountId: 7);
      final MovementDraft sin =
          MovementDraft(amount: 1, date: DateTime(2026, 12, 1));
      expect(con.toExpenseJson()['accountId'], 7);
      expect(con.toIncomeJson()['accountId'], 7);
      expect(con.hasLink, isTrue);
      expect(sin.toExpenseJson().containsKey('accountId'), isFalse);
      expect(sin.toIncomeJson().containsKey('accountId'), isFalse);
      expect(sin.hasLink, isFalse);
    });
  });
}

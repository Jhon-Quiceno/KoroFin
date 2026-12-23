import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:korofin_mobile/core/network/api_client.dart';
import 'package:korofin_mobile/data/formatters.dart';
import 'package:korofin_mobile/data/monthly_report_pdf.dart';
import 'package:korofin_mobile/data/repositories/report_repository.dart';
import 'package:korofin_mobile/models/analysis.dart';
import 'package:korofin_mobile/models/movement.dart';
import 'package:korofin_mobile/models/report.dart';
import 'package:korofin_mobile/screens/reports/export_sheet.dart';
import 'package:korofin_mobile/theme/app_theme.dart';
import 'package:korofin_mobile/widgets/cards/balance_card.dart';

import '../support/capturing_adapter.dart';

AnalysisSummary _summary(List<MonthlyTotal> series, {int month = 1}) =>
    AnalysisSummary(
      year: 2027,
      month: month,
      totalIncome: 0,
      totalExpense: 0,
      totalSavings: 0,
      savingsRate: 0,
      topExpenseCategories: const <CategoryTotal>[],
      monthlySeries: series,
    );

void main() {
  setUpAll(() async => initializeDateFormatting('es_CO'));

  test('el rango es el mes completo o el año completo', () {
    const month = ExportChoice(ExportKind.accountsCsv, wholeYear: false);
    const year = ExportChoice(ExportKind.accountsCsv, wholeYear: true);
    expect(month.range(DateTime(2028, 2)),
        (from: DateTime(2028, 2), to: DateTime(2028, 2, 29)));
    expect(year.range(DateTime(2028, 2)),
        (from: DateTime(2028), to: DateTime(2028, 12, 31)));
  });

  test('el CSV lleva BOM para que Excel lea las tildes', () {
    expect(csvBytes('Descripción').take(3), <int>[0xEF, 0xBB, 0xBF]);
    expect(utf8.decode(csvBytes('Descripción').skip(3).toList()),
        'Descripción');
  });

  test('las cuentas se piden a su propio endpoint con el rango', () async {
    final a = CapturingAdapter();
    final repo = ReportRepository(ApiClient(
        readAccessToken: () => 't', dio: Dio()..httpClientAdapter = a));
    await repo.exportAccountsCsv(
        from: DateTime(2026, 12), to: DateTime(2026, 12, 31));
    expect(a.lastRequest.path, '/api/accounts/export');
    expect(a.lastRequest.queryParameters,
        <String, dynamic>{'from': '2026-12-01', 'to': '2026-12-31'});
  });

  test('el PDF se genera con cientos de movimientos y sin movimientos',
      () async {
    final ByteData font = ByteData.sublistView(
        File('assets/fonts/HankenGrotesk.ttf').readAsBytesSync());
    Future<Uint8List> build(int count) => buildMonthlyReportPdf(
          font: font,
          monthly: const MonthlyReport(
            year: 2026,
            month: 12,
            totalIncome: 100,
            totalExpense: 50,
            totalSavings: 50,
            savingsRate: 50,
            savedInAccounts: 20,
            topExpenseCategories: <CategoryTotal>[
              CategoryTotal(categoryId: 1, categoryName: 'Niñez', total: 50),
            ],
          ),
          movements: <ReportMovement>[
            for (int i = 0; i < count; i++)
              ReportMovement(
                id: i,
                type: i.isEven ? MovementType.income : MovementType.expense,
                date: DateTime(2026, 12, i % 28 + 1),
                amount: 1000.0 + i,
                categoryName: 'Educación',
                description: 'Compra número $i',
              ),
          ],
        );
    final Uint8List large = await build(600);
    expect(latin1.decode(large.sublist(0, 5)), '%PDF-');
    expect(large.length, greaterThan((await build(0)).length));
  });

  testWidgets('con el año completo no se ofrece el PDF mensual',
      (tester) async {
    ExportChoice? choice;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Builder(
        builder: (context) => ElevatedButton(
          onPressed: () async => choice =
              await showExportSheet(context, month: DateTime(2026, 12)),
          child: const Text('abrir'),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Reporte del mes (PDF)'), findsOneWidget);
    await tester.tap(find.text('Todo 2026'));
    await tester.pumpAndSettle();
    expect(find.text('Reporte del mes (PDF)'), findsNothing);
    await tester.tap(find.text('Cuentas (CSV)'));
    await tester.pumpAndSettle();
    expect(choice!.kind, ExportKind.accountsCsv);
    expect(choice!.wholeYear, isTrue);
  });

  group('variación contra el mes anterior', () {
    test('enero compara con diciembre del año anterior', () {
      const dec =
          MonthlyTotal(year: 2026, month: 12, income: 100, expense: 30);
      expect(_summary(const <MonthlyTotal>[dec]).previousMonth, dec);
    });

    test('un mes sin movimientos no sirve de comparación', () {
      const empty = MonthlyTotal(year: 2026, month: 12, income: 0, expense: 0);
      expect(_summary(const <MonthlyTotal>[empty]).previousMonth, isNull);
      expect(_summary(const <MonthlyTotal>[]).previousMonth, isNull);
    });

    Future<void> pump(WidgetTester tester, double? previous) =>
        tester.pumpWidget(MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: BalanceCard(
              balance: 200,
              income: 300,
              expense: 100,
              previousBalance: previous,
              previousLabel: 'noviembre',
            ),
          ),
        ));

    testWidgets('dice cuánto más o menos y se oculta con el ojo',
        (tester) async {
      await pump(tester, 500);
      final Finder badge =
          find.text('${AppFormatters.currency(300)} menos que en noviembre');
      expect(badge, findsOneWidget);
      await tester.tap(find.byIcon(Icons.visibility_outlined));
      await tester.pump();
      expect(badge, findsNothing);

      await pump(tester, -100);
      await tester.tap(find.byIcon(Icons.visibility_off_outlined));
      await tester.pump();
      expect(find.text('${AppFormatters.currency(300)} más que en noviembre'),
          findsOneWidget);

      await pump(tester, null);
      expect(find.textContaining('que en'), findsNothing);
    });
  });
}

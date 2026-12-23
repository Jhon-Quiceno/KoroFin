import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/analysis.dart';
import '../models/report.dart';
import 'formatters.dart';

/// Arma el PDF del mes (cifras, gasto por categoría y movimientos) en el propio
/// teléfono, con los datos que ya muestra la pantalla de Reportes.
Future<Uint8List> buildMonthlyReportPdf({
  required MonthlyReport monthly,
  required List<ReportMovement> movements,
  required ByteData font,
}) {
  final pw.Font base = pw.Font.ttf(font);
  final pw.Document document = pw.Document(
    theme: pw.ThemeData.withFont(base: base, bold: base),
    title: 'KoroFin - Reporte mensual',
  );
  final String month = toBeginningOfSentenceCase(DateFormat('MMMM y', 'es_CO')
      .format(DateTime(monthly.year, monthly.month)));
  final double? saved = monthly.savedInAccounts;

  pw.Widget table(List<String> headers, List<List<String>> rows) =>
      pw.TableHelper.fromTextArray(
        headers: headers,
        data: rows,
        border: null,
        cellStyle: const pw.TextStyle(fontSize: 9),
        headerStyle: const pw.TextStyle(fontSize: 9, color: PdfColors.white),
        headerDecoration: const pw.BoxDecoration(color: PdfColors.blueGrey900),
        rowDecoration: const pw.BoxDecoration(
            border: pw.Border(
                bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.5))),
        headerAlignment: pw.Alignment.centerLeft,
        headerAlignments: <int, pw.Alignment>{
          headers.length - 1: pw.Alignment.centerRight,
        },
        cellAlignments: <int, pw.Alignment>{
          headers.length - 1: pw.Alignment.centerRight,
        },
      );

  pw.Widget heading(String text) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 18, bottom: 6),
        child: pw.Text(text, style: const pw.TextStyle(fontSize: 13)),
      );

  document.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    maxPages: 200,
    footer: (context) => pw.Align(
      alignment: pw.Alignment.centerRight,
      child: pw.Text('${context.pageNumber} / ${context.pagesCount}',
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
    ),
    build: (context) => <pw.Widget>[
      pw.Text('KoroFin', style: const pw.TextStyle(fontSize: 20)),
      pw.Text('Reporte de $month',
          style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey700)),
      heading('Resumen'),
      table(<String>[
        'Concepto',
        'Valor'
      ], <List<String>>[
        <String>['Ingresos', AppFormatters.currency(monthly.totalIncome)],
        <String>['Gastos', AppFormatters.currency(monthly.totalExpense)],
        <String>['Balance', AppFormatters.currency(monthly.totalSavings)],
        if (saved != null)
          <String>['Aportado a ahorros', AppFormatters.currency(saved)],
        <String>[
          'Tasa de ahorro',
          '${monthly.savingsRate.toStringAsFixed(1)} %'
        ],
      ]),
      if (monthly.topExpenseCategories.isNotEmpty) ...<pw.Widget>[
        heading('Gasto por categoría'),
        table(<String>[
          'Categoría',
          'Total'
        ], <List<String>>[
          for (final CategoryTotal c in monthly.topExpenseCategories)
            <String>[c.categoryName, AppFormatters.currency(c.total)],
        ]),
      ],
      heading('Movimientos'),
      if (movements.isEmpty)
        pw.Text('Sin movimientos este mes.',
            style: const pw.TextStyle(fontSize: 9))
      else
        table(<String>[
          'Fecha',
          'Descripción',
          'Categoría',
          'Monto'
        ], <List<String>>[
          for (final ReportMovement m in movements)
            <String>[
              AppFormatters.shortDate(m.date),
              m.description ?? '',
              m.categoryName,
              '${m.isIncome ? '+' : '-'}${AppFormatters.currency(m.amount)}',
            ],
        ]),
    ],
  ));
  return document.save();
}

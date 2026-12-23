import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';
import '../../widgets/cards/glass_card.dart';

enum ExportKind {
  pdf(Icons.picture_as_pdf_outlined, 'Reporte del mes (PDF)',
      'Resumen, categorías y movimientos'),
  movementsCsv(Icons.table_chart_outlined, 'Movimientos (CSV)',
      'Gastos e ingresos, para Excel o Sheets'),
  accountsCsv(Icons.account_balance_outlined, 'Cuentas (CSV)',
      'Todo lo que entró y salió de tus cuentas');

  const ExportKind(this.icon, this.title, this.description);

  final IconData icon;
  final String title;
  final String description;
}

class ExportChoice {
  const ExportChoice(this.kind, {required this.wholeYear});

  final ExportKind kind;
  final bool wholeYear;

  ({DateTime from, DateTime to}) range(DateTime month) => wholeYear
      ? (from: DateTime(month.year), to: DateTime(month.year, 12, 31))
      : (
          from: DateTime(month.year, month.month),
          to: DateTime(month.year, month.month + 1, 0)
        );
}

/// CSV con marca BOM: sin ella, Excel abre mal las tildes.
List<int> csvBytes(String csv) => utf8.encode('\uFEFF$csv');

Future<ExportChoice?> showExportSheet(BuildContext context,
        {required DateTime month}) =>
    showModalBottomSheet<ExportChoice>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _ExportSheet(month: month),
    );

class _ExportSheet extends StatefulWidget {
  const _ExportSheet({required this.month});

  final DateTime month;

  @override
  State<_ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends State<_ExportSheet> {
  bool _wholeYear = false;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    final String month = toBeginningOfSentenceCase(
        DateFormat('MMMM', 'es_CO').format(widget.month));
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Exportar', style: AppTextStyles.titleLarge(koro.foreground)),
            const SizedBox(height: AppSpacing.lg),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: false, label: Text(month)),
                ButtonSegment(
                    value: true, label: Text('Todo ${widget.month.year}')),
              ],
              selected: {_wholeYear},
              onSelectionChanged: (s) => setState(() => _wholeYear = s.first),
            ),
            for (final ExportKind kind in ExportKind.values)
              // El PDF es el reporte de un mes: con el año completo no aplica.
              if (!(_wholeYear && kind == ExportKind.pdf)) ...[
                const SizedBox(height: AppSpacing.md),
                GlassCard(
                  onTap: () => Navigator.of(context)
                      .pop(ExportChoice(kind, wholeYear: _wholeYear)),
                  child: Row(
                    children: [
                      Icon(kind.icon, color: koro.foreground),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(kind.title,
                                style: AppTextStyles.titleMedium(
                                    koro.foreground)),
                            Text(kind.description,
                                style: AppTextStyles.bodyMedium(
                                    koro.mutedForeground)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
          ],
        ),
      ),
    );
  }
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/network/api_exception.dart';
import '../../data/formatters.dart';
import '../../data/monthly_report_pdf.dart';
import '../../data/repositories/report_repository.dart';
import '../../models/analysis.dart';
import '../../models/report.dart';
import '../../state/reports/report_controller.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';
import '../../widgets/cards/kpi_card.dart';
import '../../widgets/cards/glass_card.dart';
import '../../widgets/charts/trend_line_chart.dart';
import 'export_sheet.dart';

/// Pantalla 12 — Reportes: selector de mes, KPIs, tendencia de ahorro de 6
/// meses y la tabla de movimientos del período.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  bool _exporting = false;

  /// Pide qué exportar, lo genera y abre el selector de compartir del sistema.
  /// El archivo solo vive en la carpeta temporal del teléfono.
  Future<void> _export(DateTime month, ReportData? data) async {
    final ExportChoice? choice = await showExportSheet(context, month: month);
    if (choice == null || !mounted) return;
    setState(() => _exporting = true);
    try {
      final ReportRepository repo = ref.read(reportRepositoryProvider);
      final (:from, :to) = choice.range(month);
      final String period = choice.wholeYear
          ? '${month.year}'
          : DateFormat('yyyy-MM').format(month);
      final (String fileName, List<int> bytes) = switch (choice.kind) {
        ExportKind.pdf => (
            'korofin-reporte-$period.pdf',
            await buildMonthlyReportPdf(
              monthly: data!.monthly,
              movements: data.movements,
              font: await rootBundle.load('assets/fonts/HankenGrotesk.ttf'),
            ),
          ),
        ExportKind.movementsCsv => (
            'korofin-movimientos-$period.csv',
            csvBytes(await repo.exportCsv(from: from, to: to)),
          ),
        ExportKind.accountsCsv => (
            'korofin-cuentas-$period.csv',
            csvBytes(await repo.exportAccountsCsv(from: from, to: to)),
          ),
      };

      final Directory dir = await getTemporaryDirectory();
      final File file = File('${dir.path}/$fileName');
      await file.writeAsBytes(bytes);

      if (!mounted) return;
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path)], fileNameOverrides: [fileName]),
      );
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('No se pudo generar el archivo. Intenta de nuevo.')));
      }
      rethrow; // que también llegue al reporte de fallos
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final DateTime month = ref.watch(selectedReportMonthProvider);
    final koro = context.koroColors;
    final AsyncValue<ReportData> report = ref.watch(reportProvider);
    final AsyncValue<List<MonthlyTotal>> trend = ref.watch(reportTrendProvider);

    void shift(int months) {
      ref.read(selectedReportMonthProvider.notifier).state =
          DateTime(month.year, month.month + months);
    }

    final bool isCurrentOrFuture = !month.isBefore(
      DateTime(DateTime.now().year, DateTime.now().month),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reportes'),
        actions: [
          IconButton(
            tooltip: 'Exportar reporte',
            onPressed: _exporting || !report.hasValue
                ? null
                : () => _export(month, report.valueOrNull),
            icon: _exporting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.download_outlined),
          ),
        ],
      ),
      body: report.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _ErrorView(
          message: error is ApiException
              ? error.message
              : 'No se pudo cargar el reporte.',
          onRetry: () => ref.invalidate(reportProvider),
        ),
        data: (data) => ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  onPressed: () => shift(-1),
                  icon: const Icon(Icons.chevron_left),
                ),
                Text(
                  toBeginningOfSentenceCase(
                        DateFormat('MMMM y', 'es_CO').format(month),
                      ) ??
                      '',
                  style: AppTextStyles.titleMedium(koro.foreground),
                ),
                IconButton(
                  onPressed: isCurrentOrFuture ? null : () => shift(1),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: AppSpacing.md,
              crossAxisSpacing: AppSpacing.md,
              childAspectRatio: 1.2,
              children: [
                KpiCard(
                  label: 'Ingresos',
                  value: AppFormatters.currency(data.monthly.totalIncome),
                  icon: Icons.arrow_downward_rounded,
                  color: koro.success,
                ),
                KpiCard(
                  label: 'Gastos',
                  value: AppFormatters.currency(data.monthly.totalExpense),
                  icon: Icons.arrow_upward_rounded,
                  color: koro.danger,
                ),
                KpiCard(
                  label: 'Balance',
                  value: AppFormatters.currency(data.monthly.totalSavings),
                  icon: Icons.savings_outlined,
                  color: koro.info,
                  trend: data.monthly.totalSavings >= 0 ? 'Positivo' : 'Negativo',
                ),
                KpiCard(
                  label: 'Tasa de ahorro',
                  value: '${data.monthly.savingsRate.toStringAsFixed(1)}%',
                  icon: Icons.trending_up_rounded,
                  color: koro.warning,
                  trend: data.monthly.savedInAccounts == null
                      ? null
                      : 'A ahorros: ${AppFormatters.currency(data.monthly.savedInAccounts!)}',
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            _GlassSection(
              title: 'Balance (últimos 6 meses)',
              child: trend.maybeWhen(
                data: (series) => TrendLineChart(
                  months: [
                    for (final m in series)
                      toBeginningOfSentenceCase(
                            DateFormat('MMM', 'es_CO')
                                .format(DateTime(2020, m.month)),
                          ) ??
                          '',
                  ],
                  values: [for (final m in series) m.savings],
                ),
                orElse: () => const SizedBox(
                  height: 120,
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            if (data.monthly.topExpenseCategories.isNotEmpty) ...[
              _GlassSection(
                title: 'Gasto por categoría',
                child: Column(
                  children: [
                    for (final CategoryTotal c
                        in data.monthly.topExpenseCategories)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            vertical: AppSpacing.xs),
                        child: Row(
                          children: [
                            Expanded(
                                child: Text(c.categoryName,
                                    style: AppTextStyles.bodyMedium(
                                        koro.foreground))),
                            Text(AppFormatters.currency(c.total),
                                style:
                                    AppTextStyles.numericSmall(koro.foreground)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
            ],
            Text('Movimientos del período',
                style: AppTextStyles.titleMedium(koro.foreground)),
            const SizedBox(height: AppSpacing.sm),
            if (data.movements.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                child: Text('Sin movimientos en este mes.',
                    style: AppTextStyles.bodyMedium(koro.mutedForeground)),
              )
            else
              for (final ReportMovement m in data.movements)
                _ReportMovementRow(movement: m),
          ],
        ),
      ),
    );
  }
}

class _ReportMovementRow extends StatelessWidget {
  const _ReportMovementRow({required this.movement});

  final ReportMovement movement;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  movement.description?.isNotEmpty == true
                      ? movement.description!
                      : movement.categoryName,
                  style: AppTextStyles.bodyMediumMedium(koro.foreground),
                ),
                Text(
                  '${movement.categoryName} · '
                  '${AppFormatters.shortDate(movement.date)}',
                  style: AppTextStyles.labelSmall(koro.mutedForeground),
                ),
              ],
            ),
          ),
          Text(
            '${movement.isIncome ? '+' : '-'}'
            '${AppFormatters.currency(movement.amount)}',
            style: AppTextStyles.numericSmall(
                movement.isIncome ? koro.success : koro.danger),
          ),
        ],
      ),
    );
  }
}

/// Sección de vidrio con título en mayúsculas pequeñas.
class _GlassSection extends StatelessWidget {
  const _GlassSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    return GlassCard(
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title.toUpperCase(),
                style: AppTextStyles.labelSmall(koro.mutedForeground)),
            const SizedBox(height: AppSpacing.md),
            child,
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: AppSpacing.lg),
              FilledButton.tonal(
                  onPressed: onRetry, child: const Text('Reintentar')),
            ],
          ),
        ),
      );
}

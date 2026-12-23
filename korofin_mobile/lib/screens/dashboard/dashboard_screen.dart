import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../data/category_visuals.dart';
import '../../data/formatters.dart';
import '../../models/account.dart';
import '../../models/ai.dart';
import '../../models/analysis.dart';
import '../../models/budget.dart';
import '../../models/debt.dart';
import '../../models/recurring_payment.dart';
import '../../state/accounts/accounts_controller.dart';
import '../../state/ai/ai_controller.dart';
import '../../state/auth/auth_controller.dart';
import '../../state/budgets/budgets_controller.dart';
import '../../state/dashboard/dashboard_controller.dart';
import '../../state/debts/debts_controller.dart';
import '../../state/recurring/recurring_controller.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';
import '../../widgets/cards/balance_card.dart';
import '../../widgets/cards/glass_card.dart';
import '../../widgets/cards/section_card.dart';
import '../../widgets/charts/category_donut_chart.dart';
import '../../widgets/charts/income_expense_bar_chart.dart';
import '../../widgets/common/offline_queue_banner.dart';
import '../../widgets/nav/app_header.dart';
import '../accounts/account_visuals.dart';
import '../quick_add/quick_add_sheet.dart';

/// Pantalla 3 — Dashboard/Inicio: cifras del mes desde `/api/analysis/summary`,
/// gráficos, y tarjetas contextuales de predicción y recomendaciones.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<DashboardData> dashboard = ref.watch(dashboardProvider);
    final String name = ref.watch(
      authControllerProvider.select((s) => s.user?.name.split(' ').first ?? ''),
    );

    final AsyncValue<AiInsight?> insight = ref.watch(latestInsightProvider);
    // Deudas y servicios alimentan las tarjetas de alerta; si todavía no cargan
    // (o fallan) simplemente no se muestran.
    final List<Debt> debts = ref.watch(debtsProvider).valueOrNull ?? const <Debt>[];
    final List<RecurringPayment> services =
        ref.watch(recurringPaymentsProvider).valueOrNull ??
            const <RecurringPayment>[];

    final List<Account>? accounts = ref.watch(accountsProvider).valueOrNull;
    final List<Budget>? budgets = ref.watch(budgetsProvider).valueOrNull;

    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppHeader(
            title: name.isEmpty ? 'Hola' : 'Hola, $name',
            subtitle: 'Así va tu mes en KoroFin',
            onNotificationsTap: () => context.push('/notifications'),
            onProfileTap: () => context.push('/settings'),
          ),
          const OfflineQueueBanner(),
          Expanded(
            child: dashboard.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => _ErrorView(
                message: error is ApiException
                    ? error.message
                    : 'No se pudo cargar el resumen.',
                onRetry: () => ref.read(dashboardProvider.notifier).refresh(),
              ),
              data: (data) => RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(latestInsightProvider);
                  ref.invalidate(accountsProvider);
                  ref.invalidate(budgetsProvider);
                  await ref.read(dashboardProvider.notifier).refresh();
                },
                child: _DashboardBody(
                  data: data,
                  insight: insight.valueOrNull,
                  debts: debts,
                  services: services,
                  accounts: accounts,
                  budgets: budgets,
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => showQuickAddSheet(context, ref),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _DashboardBody extends StatelessWidget {
  const _DashboardBody({
    required this.data,
    this.insight,
    this.debts = const <Debt>[],
    this.services = const <RecurringPayment>[],
    this.accounts,
    this.budgets,
  });

  final DashboardData data;
  final AiInsight? insight;
  final List<Debt> debts;
  final List<RecurringPayment> services;

  /// `null` mientras cargan o si fallaron: la tarjeta se muestra sin cifra.
  final List<Account>? accounts;
  final List<Budget>? budgets;

  /// Deuda a destacar: la no saldada que vence primero (o, sin fechas, la de
  /// mayor saldo pendiente).
  Debt? get _featuredDebt {
    final List<Debt> open = debts.where((d) => !d.isSettled).toList();
    if (open.isEmpty) return null;
    open.sort((a, b) {
      final DateTime? da = a.dueDate;
      final DateTime? db = b.dueDate;
      if (da != null && db != null) return da.compareTo(db);
      if (da != null) return -1;
      if (db != null) return 1;
      return b.remainingAmount.compareTo(a.remainingAmount);
    });
    return open.first;
  }

  Widget _accountsCard(BuildContext context) {
    final List<Account>? list = accounts;
    final bool hasTotal = list != null && list.isNotEmpty;
    return _ShortcutCard(
      label: 'CUENTAS Y AHORROS',
      text: hasTotal
          ? AppFormatters.currency(activeAccountsTotal(list))
          : list == null
              ? 'Ver tus cuentas'
              : 'Registra tu efectivo, banco o ahorros',
      isFigure: hasTotal,
      onTap: () => context.push('/accounts'),
    );
  }

  Widget _budgetsCard(BuildContext context) {
    final koro = context.koroColors;
    final List<Budget> list = budgets ?? const <Budget>[];
    int count(BudgetLevel level) => list.where((b) => b.level == level).length;
    final int exceeded = count(BudgetLevel.exceeded);
    final int warning = count(BudgetLevel.warning);
    final (String text, Color color) = budgets == null
        ? ('Ver tus presupuestos', koro.foreground)
        : list.isEmpty
            ? ('Ponle un tope mensual a tus gastos', koro.foreground)
            : exceeded > 0
                ? (
                    exceeded == 1
                        ? '1 categoría en su límite'
                        : '$exceeded categorías en su límite',
                    koro.danger
                  )
                : warning > 0
                    ? (
                        warning == 1
                            ? '1 categoría cerca del límite'
                            : '$warning categorías cerca del límite',
                        koro.warning
                      )
                    : ('Vas dentro de lo previsto', koro.success);
    return _ShortcutCard(
      label: 'PRESUPUESTOS',
      text: text,
      color: color,
      onTap: () => context.push('/budgets'),
    );
  }

  List<RecurringPayment> get _dueServices =>
      services.where((r) => r.isDueSoon).toList()
        ..sort((a, b) => a.nextPaymentDate.compareTo(b.nextPaymentDate));

  String _monthShort(int month) =>
      toBeginningOfSentenceCase(
          DateFormat('MMM', 'es_CO').format(DateTime(2020, month))) ??
      '';

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    final AnalysisSummary s = data.summary;

    final List<(String, double, double)> barData = <(String, double, double)>[
      for (final MonthlyTotal m in s.monthlySeries)
        (_monthShort(m.month), m.income, m.expense),
    ];

    final List<DonutEntry> donut = <DonutEntry>[
      for (final CategoryTotal c in s.topExpenseCategories)
        (
          label: c.categoryName,
          value: c.total,
          color: CategoryVisuals.colorForName(c.categoryName),
        ),
    ];

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, 96),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BalanceCard(
            balance: s.totalSavings,
            income: s.totalIncome,
            expense: s.totalExpense,
            previousBalance: s.previousMonth?.savings,
            previousLabel: s.previousMonth == null
                ? null
                : DateFormat('MMMM', 'es_CO')
                    .format(DateTime(2020, s.previousMonth!.month)),
          ),
          if (insight != null) ...[
            const SizedBox(height: AppSpacing.xxxl),
            _AiInsightCard(
              message: insight!.content,
              onTap: () => context.go('/assistant'),
            ),
          ],
          const SizedBox(height: AppSpacing.section),
          _CashFlowCard(income: s.totalIncome, expense: s.totalExpense),
          const SizedBox(height: AppSpacing.lg),
          _accountsCard(context),
          const SizedBox(height: AppSpacing.lg),
          _budgetsCard(context),
          if (_featuredDebt != null) ...[
            const SizedBox(height: AppSpacing.xxxl),
            _AlertCard(
              icon: Icons.credit_card_outlined,
              color: koro.danger,
              label: 'DEUDA PENDIENTE',
              title: _featuredDebt!.name,
              description: _featuredDebt!.dueDate == null
                  ? 'Saldo por pagar.'
                  : 'Vence el ${DateFormat('d MMM', 'es_CO').format(_featuredDebt!.dueDate!)}.',
              actionLabel: 'Ver deudas',
              trailing: AppFormatters.currency(_featuredDebt!.remainingAmount),
              onTap: () => context.go('/debts'),
            ),
          ],
          if (_dueServices.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            _AlertCard(
              icon: Icons.receipt_long_outlined,
              color: koro.warning,
              label: 'SERVICIOS POR VENCER',
              title: _dueServices.first.name,
              description: _dueServices.length == 1
                  ? 'Próximo pago de tus servicios recurrentes.'
                  : '${_dueServices.length} servicios vencen pronto.',
              actionLabel: 'Pagar',
              trailing: AppFormatters.currency(_dueServices.first.amount),
              onTap: () => context.go('/debts'),
            ),
          ],
          if (data.prediction != null) ...[
            const SizedBox(height: AppSpacing.xxxl),
            _AlertCard(
              icon: Icons.auto_awesome_outlined,
              color: koro.success,
              label: 'PROYECCIÓN DE FIN DE MES',
              title: 'Proyección de fin de mes',
              description:
                  'A este ritmo cerrarías el mes gastando ${AppFormatters.currency(data.prediction!.projectedExpense)} '
                  '(${data.prediction!.daysElapsed}/${data.prediction!.daysInMonth} días).',
              actionLabel: 'Hablar con el asistente',
              onTap: () => context.go('/assistant'),
            ),
          ],
          for (final r in data.recommendations) ...[
            const SizedBox(height: AppSpacing.lg),
            _AlertCard(
              icon: Icons.lightbulb_outline,
              color: koro.info,
              label: 'RECOMENDACIÓN',
              title: r.title,
              description: r.message,
              actionLabel: 'Ver movimientos',
              onTap: () => context.go('/movements'),
            ),
          ],
          const SizedBox(height: AppSpacing.section),
          const _SectionLabel('ACCESOS RÁPIDOS'),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: _QuickAccess(
                  icon: Icons.swap_vert_rounded,
                  label: 'Movimientos',
                  onTap: () => context.go('/movements'),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: _QuickAccess(
                  icon: Icons.psychology_outlined,
                  label: 'Asistente',
                  onTap: () => context.go('/assistant'),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: _QuickAccess(
                  icon: Icons.bar_chart_rounded,
                  label: 'Reportes',
                  onTap: () => context.push('/reports'),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.section),
          SectionCard(
            title: 'Ingresos vs. gastos',
            child: barData.isEmpty
                ? const _Empty('Sin datos del período')
                : IncomeExpenseBarChart(data: barData),
          ),
          const SizedBox(height: AppSpacing.xxxl),
          SectionCard(
            title: 'Gastos por categoría',
            child: donut.isEmpty
                ? const _Empty('Todavía no registraste gastos este mes')
                : CategoryDonutChart(entries: donut),
          ),
          const SizedBox(height: AppSpacing.xxxl),
          GlassCard(
            onTap: () => context.push('/reports'),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _SectionLabel('TASA DE AHORRO'),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        '${s.savingsRate.toStringAsFixed(1)}%',
                        style: AppTextStyles.numericLarge(koro.foreground),
                      ),
                      Text(
                        s.savedInAccounts == null
                            ? 'Lo que te sobró de tus ingresos'
                            : 'A tus ahorros este mes: '
                                '${AppFormatters.currency(s.savedInAccounts!)}',
                        style: AppTextStyles.labelSmall(koro.mutedForeground),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () => context.push('/reports'),
                  child: const Text('Ver reporte'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Etiqueta de sección en mayúsculas pequeñas.
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: AppTextStyles.caption(context.koroColors.mutedForeground)
            .copyWith(letterSpacing: 1.2),
      );
}

/// Acceso a una sección con su estado resumido en una línea.
class _ShortcutCard extends StatelessWidget {
  const _ShortcutCard({
    required this.label,
    required this.text,
    required this.onTap,
    this.isFigure = false,
    this.color,
  });

  final String label;
  final String text;
  final VoidCallback onTap;
  final bool isFigure;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    final Color textColor = color ?? koro.foreground;
    return GlassCard(
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SectionLabel(label),
                const SizedBox(height: AppSpacing.sm),
                Text(text,
                    style: isFigure
                        ? AppTextStyles.numericData(textColor)
                        : AppTextStyles.bodyLarge(textColor)),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: koro.mutedForeground),
        ],
      ),
    );
  }
}

/// Tarjeta de vidrio con el insight de la IA.
class _AiInsightCard extends StatelessWidget {
  const _AiInsightCard({required this.message, required this.onTap});

  final String message;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    return GlassCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.psychology_outlined, size: 20, color: koro.accent),
              const SizedBox(width: AppSpacing.sm),
              const _SectionLabel('AI INSIGHT'),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(message,
              style: AppTextStyles.bodyMedium(koro.foreground),
              maxLines: 6,
              overflow: TextOverflow.ellipsis),
          const SizedBox(height: AppSpacing.md),
          Text('Abrir el asistente →',
              style: AppTextStyles.labelMedium(koro.accent)),
        ],
      ),
    );
  }
}

/// "Flujo de Caja": barras de progreso de ingresos y gastos del mes.
class _CashFlowCard extends StatelessWidget {
  const _CashFlowCard({required this.income, required this.expense});

  final double income;
  final double expense;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    final double max = income > expense ? income : expense;
    double ratio(double v) => max <= 0 ? 0 : (v / max).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Flujo de Caja',
            style: AppTextStyles.titleLarge(koro.foreground)),
        const SizedBox(height: AppSpacing.lg),
        GlassCard(
          child: Column(
            children: [
              _FlowRow(
                label: 'Ingresos',
                amount: income,
                ratio: ratio(income),
                color: koro.success,
              ),
              const SizedBox(height: AppSpacing.xxl),
              _FlowRow(
                label: 'Gastos',
                amount: expense,
                ratio: ratio(expense),
                color: koro.danger,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FlowRow extends StatelessWidget {
  const _FlowRow({
    required this.label,
    required this.amount,
    required this.ratio,
    required this.color,
  });

  final String label;
  final double amount;
  final double ratio;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(label,
                  style: AppTextStyles.labelMedium(koro.mutedForeground)),
            ),
            Text(AppFormatters.currency(amount),
                style: AppTextStyles.numericSmall(koro.foreground)),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadii.pill),
          child: Stack(
            children: [
              Container(
                  height: 8, color: koro.foreground.withValues(alpha: 0.1)),
              FractionallySizedBox(
                widthFactor: ratio,
                child: Container(
                  height: 8,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [color, color.withValues(alpha: 0.6)],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Tarjeta de alerta con barra de acento izquierda.
class _AlertCard extends StatelessWidget {
  const _AlertCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.title,
    required this.description,
    required this.actionLabel,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String title;
  final String description;
  final String actionLabel;
  final VoidCallback onTap;

  /// Monto destacado a la derecha del título (deuda pendiente, servicio).
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    return GlassCard(
      accentColor: color,
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl, AppSpacing.lg, AppSpacing.lg, AppSpacing.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: color),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SectionLabel(label),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(title,
                          style: AppTextStyles.titleMedium(koro.foreground)),
                    ),
                    if (trailing != null) ...[
                      const SizedBox(width: AppSpacing.sm),
                      Text(trailing!,
                          style: AppTextStyles.numericSmall(color)),
                    ],
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(description,
                    style: AppTextStyles.bodyMedium(koro.mutedForeground)),
                const SizedBox(height: AppSpacing.sm),
                Text('$actionLabel →',
                    style: AppTextStyles.labelMedium(koro.accent)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickAccess extends StatelessWidget {
  const _QuickAccess({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(
          vertical: AppSpacing.lg, horizontal: AppSpacing.sm),
      child: Column(
        children: [
          Icon(icon, size: 24, color: koro.foreground),
          const SizedBox(height: AppSpacing.sm),
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.labelSmall(koro.mutedForeground)),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
      );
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

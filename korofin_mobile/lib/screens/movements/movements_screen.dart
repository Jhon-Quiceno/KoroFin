import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../data/category_visuals.dart';
import '../../data/formatters.dart';
import '../../models/movement.dart';
import '../../state/movements/movements_controller.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_theme.dart';
import '../../widgets/cards/glass_card.dart';
import '../../widgets/common/empty_state.dart';
import '../../widgets/common/offline_queue_banner.dart';
import '../../widgets/nav/app_header.dart';
import '../quick_add/quick_add_sheet.dart';
import 'transaction_form_sheet.dart';

/// Aloja Gastos (pantalla 4) e Ingresos (pantalla 7) como tabs del destino
/// "Movimientos" del bottom-nav. Cada tab lista contra `/api/expenses` o
/// `/api/incomes` con scroll infinito y pull-to-refresh.
class MovementsScreen extends ConsumerStatefulWidget {
  const MovementsScreen({super.key});

  @override
  ConsumerState<MovementsScreen> createState() => _MovementsScreenState();
}

class _MovementsScreenState extends ConsumerState<MovementsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this)
    ..addListener(() => setState(() {}));

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          AppHeader(
            title: 'Movimientos',
            subtitle: 'Ingresos y gastos',
            onNotificationsTap: () => context.push('/notifications'),
            onProfileTap: () => context.push('/settings'),
          ),
          const OfflineQueueBanner(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: Row(
              children: [
                _PillTabs(
                  labels: const ['Gastos', 'Ingresos'],
                  index: _tabs.index,
                  onChanged: (i) => _tabs.animateTo(i),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Importar extracto',
                  onPressed: () => context.push('/import-statement'),
                  icon: const Icon(Icons.upload_file_outlined),
                ),
                TextButton.icon(
                  onPressed: () => context.push('/categories'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding:
                        const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                  ),
                  icon: const Icon(Icons.category_outlined, size: 18),
                  label: const Text('Categorías'),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: const [
                _MovementList(type: MovementType.expense),
                _MovementList(type: MovementType.income),
              ],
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

/// Selector Gastos/Ingresos: píldora de `accent` sobre la opción activa.
class _PillTabs extends StatelessWidget {
  const _PillTabs({
    required this.labels,
    required this.index,
    required this.onChanged,
  });

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(
        color: koro.glassFill,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: koro.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < labels.length; i++)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                constraints: const BoxConstraints(minHeight: 40),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                decoration: BoxDecoration(
                  color: i == index ? koro.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                ),
                child: Text(
                  labels[i],
                  style: AppTextStyles.labelMedium(
                    i == index ? koro.onAccent : koro.mutedForeground,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MovementList extends ConsumerStatefulWidget {
  const _MovementList({required this.type});

  final MovementType type;

  @override
  ConsumerState<_MovementList> createState() => _MovementListState();
}

class _MovementListState extends ConsumerState<_MovementList> {
  final ScrollController _scroll = ScrollController();
  DateTimeRange? _dateFilter;
  String? _categoryFilter;

  bool get _isExpense => widget.type == MovementType.expense;

  // Piso razonable para no permitir fechas disparatadamente antiguas; no hay
  // forma simple de consultar la fecha de creación de la cuenta desde este
  // controller.
  DateTime get _firstSelectableDate => DateTime(DateTime.now().year - 5);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 400) {
      ref.read(movementsProvider(widget.type).notifier).loadMore();
    }
  }

  Future<void> _pickDateFilter() async {
    final _DateFilterMode? mode = await showModalBottomSheet<_DateFilterMode>(
      context: context,
      showDragHandle: true,
      builder: (context) => const _DateFilterModeSheet(),
    );
    if (mode == null || !mounted) return;
    switch (mode) {
      case _DateFilterMode.day:
        final DateTime? picked = await showDatePicker(
          context: context,
          initialDate: _dateFilter?.start ?? DateTime.now(),
          firstDate: _firstSelectableDate,
          lastDate: DateTime.now(),
        );
        if (picked != null) {
          setState(
              () => _dateFilter = DateTimeRange(start: picked, end: picked));
        }
      case _DateFilterMode.range:
        final DateTimeRange? picked = await showDateRangePicker(
          context: context,
          firstDate: _firstSelectableDate,
          lastDate: DateTime.now(),
          initialDateRange: _dateFilter,
        );
        if (picked != null) setState(() => _dateFilter = picked);
    }
  }

  void _clearDateFilter() => setState(() => _dateFilter = null);

  Future<void> _pickCategoryFilter(List<String> names) async {
    final String? picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => _CategoryFilterSheet(
        names: names,
        selected: _categoryFilter,
        income: !_isExpense,
      ),
    );
    if (picked == null || !mounted) return;
    // La cadena vacía es "Todas": quita el filtro.
    setState(() => _categoryFilter = picked.isEmpty ? null : picked);
  }

  List<Movement> _applyFilters(List<Movement> items) {
    final DateTimeRange? range = _dateFilter;
    final String? category = _categoryFilter;
    if (range == null && category == null) return items;
    final DateTime start = range == null
        ? DateTime(0)
        : DateTime(range.start.year, range.start.month, range.start.day);
    final DateTime end = range == null
        ? DateTime(9999)
        : DateTime(range.end.year, range.end.month, range.end.day, 23, 59, 59);
    return items
        .where((m) =>
            !m.date.isBefore(start) &&
            !m.date.isAfter(end) &&
            (category == null || (m.categoryName ?? _noCategory) == category))
        .toList(growable: false);
  }

  Future<void> _edit(Movement movement) async {
    final MovementFormResult? result = await showTransactionForm(
      context,
      type: widget.type,
      initial: movement,
      allowLinks: false,
    );
    if (result == null) return;
    await _guard(() => ref
        .read(movementsProvider(widget.type).notifier)
        .edit(movement.id, result.draft));
  }

  Future<bool?> _confirmDelete(BuildContext context) => showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('¿Borrar el movimiento?'),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Borrar')),
          ],
        ),
      );

  /// Confirma y anula un movimiento ligado. Devuelve siempre `false`: la fila la
  /// quita el estado al confirmarse en el backend, y si este lo rechaza (por
  /// ejemplo, una compra ya pagada) se queda en su sitio.
  Future<bool> _confirmVoid(Movement movement) async {
    final String kind = movement.isIncome ? 'ingreso' : 'gasto';
    final String effect = movement.isLinkedToAccount
        ? 'el saldo de la cuenta vuelve a como estaba'
        : movement.debtPaymentId != null
            ? 'la deuda vuelve a subir por ese monto'
            : 'la tarjeta recupera ese cupo';
    final bool ok = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text('¿Anular el $kind?'),
            content: Text('Sale de tus movimientos y reportes, y $effect.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Cancelar')),
              FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Anular')),
            ],
          ),
        ) ??
        false;
    if (ok) {
      await _guard(() => ref
          .read(movementsProvider(widget.type).notifier)
          .voidMovement(movement.id));
    }
    return false;
  }

  Future<void> _delete(Movement movement) async {
    await _guard(() =>
        ref.read(movementsProvider(widget.type).notifier).remove(movement.id));
  }

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Movement>> movements =
        ref.watch(movementsProvider(widget.type));
    final controller = ref.read(movementsProvider(widget.type).notifier);

    return movements.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => _ErrorView(
        message: error is ApiException
            ? error.message
            : 'No se pudieron cargar los movimientos.',
        onRetry: controller.refresh,
      ),
      data: (allItems) {
        final List<Movement> items = _applyFilters(allItems);
        final bool filtered = _dateFilter != null || _categoryFilter != null;
        final _MonthStats stats = _MonthStats.from(allItems);
        final List<String> categoryNames = <String>{
          for (final Movement m in allItems) m.categoryName ?? _noCategory,
        }.toList()
          ..sort();

        // Encabezado (total, categorías, comparativa y filtros) + filas, todo
        // en un único scroll para que el pull-to-refresh y el scroll infinito
        // sigan funcionando igual.
        final List<Widget> header = [
          _MonthHeader(type: widget.type, stats: stats),
          const SizedBox(height: AppSpacing.lg),
          _CategoriesCard(type: widget.type, stats: stats),
          const SizedBox(height: AppSpacing.lg),
          _ComparisonCard(type: widget.type, stats: stats),
          const SizedBox(height: AppSpacing.xxxl),
          Text('TRANSACCIONES',
              style: AppTextStyles.caption(context.koroColors.mutedForeground)),
          const SizedBox(height: AppSpacing.sm),
          _FilterRow(
            range: _dateFilter,
            category: _categoryFilter,
            onPickDate: _pickDateFilter,
            onClearDate: _clearDateFilter,
            onPickCategory: () => _pickCategoryFilter(categoryNames),
            onClearCategory: () => setState(() => _categoryFilter = null),
          ),
          const SizedBox(height: AppSpacing.md),
        ];

        final Widget list = items.isEmpty
            ? ListView(
                controller: _scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, 96),
                children: [
                  ...header,
                  const SizedBox(height: AppSpacing.lg),
                  EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: !filtered
                        ? 'Sin movimientos todavía'
                        : 'Sin movimientos con esos filtros',
                    description: !filtered
                        ? 'Los que registres aparecerán acá.'
                        : 'Probá con otro rango de fechas o categoría.',
                  ),
                ],
              )
            : ListView.builder(
                controller: _scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, 96),
                itemCount:
                    header.length + items.length + (controller.hasMore ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index < header.length) return header[index];
                  final int i = index - header.length;
                  if (i >= items.length) {
                    return const Padding(
                      padding: EdgeInsets.all(AppSpacing.lg),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  final Movement movement = items[i];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: Dismissible(
                      key: ValueKey<int>(movement.id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: AppSpacing.lg),
                        decoration: BoxDecoration(
                          color: context.koroColors.danger
                              .withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(AppRadii.lg),
                        ),
                        child: Icon(Icons.delete_outline,
                            color: context.koroColors.danger),
                      ),
                      confirmDismiss: (_) => movement.isLinked
                          ? _confirmVoid(movement)
                          : _confirmDelete(context),
                      onDismissed: (_) => _delete(movement),
                      child: _TransactionRow(
                        movement: movement,
                        onTap: () => _edit(movement),
                      )
                          .animate()
                          .fadeIn(duration: 220.ms, curve: Curves.easeOut)
                          .slideY(begin: 0.08, end: 0, curve: Curves.easeOut),
                    ),
                  );
                },
              );

        return RefreshIndicator(
          onRefresh: controller.refresh,
          child: list,
        );
      },
    );
  }
}

const String _noCategory = 'Sin categoría';

/// Cifras del mes en curso calculadas sobre los movimientos ya cargados: total,
/// total del mes anterior y desglose por categoría.
class _MonthStats {
  const _MonthStats({
    required this.month,
    required this.total,
    required this.previousTotal,
    required this.byCategory,
  });

  final DateTime month;
  final double total;
  final double previousTotal;

  /// Categoría -> monto del mes, de mayor a menor.
  final List<MapEntry<String, double>> byCategory;

  factory _MonthStats.from(List<Movement> items) {
    final DateTime now = DateTime.now();
    final DateTime previous = DateTime(now.year, now.month - 1);
    double total = 0;
    double previousTotal = 0;
    final Map<String, double> byCategory = <String, double>{};
    for (final Movement m in items) {
      if (m.date.year == now.year && m.date.month == now.month) {
        total += m.amount;
        final String name = m.categoryName ?? _noCategory;
        byCategory[name] = (byCategory[name] ?? 0) + m.amount;
      } else if (m.date.year == previous.year &&
          m.date.month == previous.month) {
        previousTotal += m.amount;
      }
    }
    final List<MapEntry<String, double>> sorted = byCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return _MonthStats(
      month: now,
      total: total,
      previousTotal: previousTotal,
      byCategory: sorted,
    );
  }
}

/// Título de la pestaña y total del mes en grande (rojo gastos, verde ingresos).
class _MonthHeader extends StatelessWidget {
  const _MonthHeader({required this.type, required this.stats});

  final MovementType type;
  final _MonthStats stats;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    final bool expense = type == MovementType.expense;
    final String month = DateFormat('MMMM y', 'es_CO').format(stats.month);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(expense ? 'Gastos' : 'Ingresos',
            style: AppTextStyles.headlineMedium(koro.foreground)),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'TOTAL DE ${month.toUpperCase()}',
          style: AppTextStyles.caption(koro.mutedForeground),
        ),
        const SizedBox(height: AppSpacing.xs),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            AppFormatters.currency(stats.total),
            style: AppTextStyles.numericLarge(
                expense ? koro.danger : koro.success),
          ),
        ),
      ],
    );
  }
}

/// Tarjeta "Categorías": dona del mes y leyenda con porcentajes.
class _CategoriesCard extends StatelessWidget {
  const _CategoriesCard({required this.type, required this.stats});

  final MovementType type;
  final _MonthStats stats;

  static const int _maxLegend = 5;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    final bool income = type == MovementType.income;

    // Las categorías menores se agrupan en "Otras" para que la leyenda no crezca.
    final List<MapEntry<String, double>> shown =
        stats.byCategory.take(_maxLegend).toList();
    final double rest = stats.byCategory
        .skip(_maxLegend)
        .fold<double>(0, (sum, e) => sum + e.value);
    final List<({String name, double value, Color color})> slices = [
      for (final e in shown)
        (
          name: e.key,
          value: e.value,
          color: CategoryVisuals.colorForName(e.key, income: income),
        ),
      if (rest > 0) (name: 'Otras', value: rest, color: koro.mutedForeground),
    ];

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Categorías', style: AppTextStyles.titleMedium(koro.foreground)),
          const SizedBox(height: AppSpacing.lg),
          if (slices.isEmpty || stats.total <= 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
              child: Center(
                child: Text('Sin movimientos este mes',
                    style: AppTextStyles.bodyMedium(koro.mutedForeground)),
              ),
            )
          else
            Row(
              children: [
                SizedBox(
                  width: 128,
                  height: 128,
                  child: PieChart(
                    PieChartData(
                      sectionsSpace: 2,
                      centerSpaceRadius: 40,
                      startDegreeOffset: -90,
                      sections: [
                        for (final s in slices)
                          PieChartSectionData(
                            value: s.value,
                            color: s.color,
                            radius: 18,
                            showTitle: false,
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.lg),
                Expanded(
                  child: Column(
                    children: [
                      for (final s in slices)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                    color: s.color, shape: BoxShape.circle),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Text(
                                  s.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.bodyMedium(
                                      koro.foreground),
                                ),
                              ),
                              Text(
                                '${(s.value / stats.total * 100).round()}%',
                                style: AppTextStyles.labelSmall(
                                    koro.mutedForeground),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Comparativa "vs mes anterior". Para gastos subir es malo; para ingresos, bueno.
class _ComparisonCard extends StatelessWidget {
  const _ComparisonCard({required this.type, required this.stats});

  final MovementType type;
  final _MonthStats stats;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    final bool expense = type == MovementType.expense;
    final bool hasPrevious = stats.previousTotal > 0;
    final double delta =
        hasPrevious ? (stats.total - stats.previousTotal) / stats.previousTotal : 0;
    final bool up = delta >= 0;
    final bool good = expense ? !up : up;
    final Color tone = good ? koro.success : koro.danger;

    return GlassCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('VS MES ANTERIOR',
                    style: AppTextStyles.caption(koro.mutedForeground)),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  hasPrevious
                      ? AppFormatters.currency(stats.previousTotal)
                      : 'Sin datos del mes anterior',
                  style: hasPrevious
                      ? AppTextStyles.numericData(koro.foreground)
                      : AppTextStyles.bodyMedium(koro.mutedForeground),
                ),
              ],
            ),
          ),
          if (hasPrevious)
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md, vertical: AppSpacing.xs),
              decoration: BoxDecoration(
                color: tone.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(AppRadii.pill),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(up ? Icons.trending_up : Icons.trending_down,
                      size: 16, color: tone),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    '${up ? '+' : '-'}${(delta.abs() * 100).toStringAsFixed(1)}%',
                    style: AppTextStyles.labelMedium(tone),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Fila de transacción: ícono en círculo, comercio, fecha y medio de pago, y
/// monto con estilo numérico (rojo gastos, verde ingresos).
class _TransactionRow extends StatelessWidget {
  const _TransactionRow({required this.movement, this.onTap});

  final Movement movement;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    final Color color = CategoryVisuals.colorForName(
      movement.categoryName,
      income: movement.isIncome,
    );
    final String? payment = movement.paymentMethod?.label;
    final String subtitle = [
      AppFormatters.relative(movement.date),
      if (payment != null) payment else movement.categoryName ?? _noCategory,
    ].join(' · ');
    return GlassCard(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md, vertical: AppSpacing.md),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(CategoryVisuals.iconForName(movement.categoryName),
                size: 20, color: color),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  movement.title,
                  style: AppTextStyles.titleMedium(koro.foreground),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: AppTextStyles.bodyMedium(koro.mutedForeground),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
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

/// Dos formas de filtrar movimientos por fecha: un día puntual o un rango.
enum _DateFilterMode { day, range }

/// Bottom sheet chico para elegir el tipo de filtro de fecha antes de abrir
/// el picker estándar correspondiente (`showDatePicker`/`showDateRangePicker`).
class _DateFilterModeSheet extends StatelessWidget {
  const _DateFilterModeSheet();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.today_outlined),
            title: const Text('Un día específico'),
            onTap: () => Navigator.of(context).pop(_DateFilterMode.day),
          ),
          ListTile(
            leading: const Icon(Icons.date_range_outlined),
            title: const Text('Un rango de fechas'),
            onTap: () => Navigator.of(context).pop(_DateFilterMode.range),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ),
    );
  }
}

/// Hoja para elegir la categoría del filtro. Devuelve '' para "Todas".
class _CategoryFilterSheet extends StatelessWidget {
  const _CategoryFilterSheet({
    required this.names,
    required this.selected,
    required this.income,
  });

  final List<String> names;
  final String? selected;
  final bool income;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.6,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: const Icon(Icons.apps_outlined),
              title: const Text('Todas las categorías'),
              trailing: selected == null
                  ? Icon(Icons.check_rounded, color: koro.accent)
                  : null,
              onTap: () => Navigator.of(context).pop(''),
            ),
            for (final String name in names)
              ListTile(
                leading: Icon(
                  CategoryVisuals.iconForName(
                      name == _noCategory ? null : name),
                  color: CategoryVisuals.colorForName(
                      name == _noCategory ? null : name,
                      income: income),
                ),
                title: Text(name),
                trailing: selected == name
                    ? Icon(Icons.check_rounded, color: koro.accent)
                    : null,
                onTap: () => Navigator.of(context).pop(name),
              ),
          ],
        ),
      ),
    );
  }
}

/// Filtros de la lista ("Fecha" y "Categoría"). El filtrado es puramente local
/// sobre los items ya cargados.
class _FilterRow extends StatelessWidget {
  const _FilterRow({
    required this.range,
    required this.category,
    required this.onPickDate,
    required this.onClearDate,
    required this.onPickCategory,
    required this.onClearCategory,
  });

  final DateTimeRange? range;
  final String? category;
  final VoidCallback onPickDate;
  final VoidCallback onClearDate;
  final VoidCallback onPickCategory;
  final VoidCallback onClearCategory;

  @override
  Widget build(BuildContext context) {
    final bool isSingleDay = range != null && range!.start == range!.end;
    final String dateLabel = range == null
        ? 'Filtrar por fecha'
        : isSingleDay
            ? AppFormatters.shortDate(range!.start)
            : '${AppFormatters.shortDate(range!.start)} – ${AppFormatters.shortDate(range!.end)}';
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        _FilterChipPill(
          icon: Icons.calendar_today_outlined,
          label: dateLabel,
          active: range != null,
          onTap: onPickDate,
          onClear: range == null ? null : onClearDate,
        ),
        _FilterChipPill(
          icon: Icons.category_outlined,
          label: category ?? 'Categoría',
          active: category != null,
          onTap: onPickCategory,
          onClear: category == null ? null : onClearCategory,
        ),
      ],
    );
  }
}

class _FilterChipPill extends StatelessWidget {
  const _FilterChipPill({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.onClear,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final koro = context.koroColors;
    final Color tone = active ? koro.accent : koro.mutedForeground;
    return Container(
      constraints: const BoxConstraints(minHeight: 40),
      decoration: BoxDecoration(
        color: koro.glassFill,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: active ? koro.accent : koro.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(AppRadii.pill),
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm,
                  onClear == null ? AppSpacing.md : AppSpacing.xs, AppSpacing.sm),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 14, color: tone),
                  const SizedBox(width: AppSpacing.xs),
                  Text(label, style: AppTextStyles.labelSmall(tone)),
                ],
              ),
            ),
          ),
          if (onClear != null)
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Quitar filtro',
              onPressed: onClear,
              icon: const Icon(Icons.close_rounded, size: 16),
            ),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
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
}

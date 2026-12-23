import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../budgets/budgets_controller.dart';
import '../dashboard/dashboard_controller.dart';
import 'report_controller.dart';

/// Recarga las cifras agregadas (Inicio, Reportes y presupuestos) tras cualquier cambio en
/// movimientos o cuentas. Recibe `ref.invalidate` para servir tanto desde un
/// controlador como desde una pantalla.
void invalidateFinancialTotals(void Function(ProviderOrFamily) invalidate) {
  invalidate(dashboardProvider);
  invalidate(reportProvider);
  invalidate(reportTrendProvider);
  invalidate(budgetsProvider);
}

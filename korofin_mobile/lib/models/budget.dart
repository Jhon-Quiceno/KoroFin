/// Presupuesto mensual de una categoría con su avance en el mes en curso
/// (`BudgetResponse`).
class Budget {
  const Budget({
    required this.categoryId,
    required this.categoryName,
    required this.monthlyAmount,
    required this.spent,
  });

  final int categoryId;
  final String categoryName;
  final double monthlyAmount;
  final double spent;

  /// Fracción gastada; pasa de 1 si se superó el presupuesto.
  double get usage => monthlyAmount <= 0 ? 0 : spent / monthlyAmount;

  /// Porcentaje entero gastado, redondeado hacia abajo como en los avisos.
  /// Se calcula en centavos enteros para no perder un punto por coma flotante.
  int get percent {
    final int limit = (monthlyAmount * 100).round();
    return limit <= 0 ? 0 : (spent * 100).round() * 100 ~/ limit;
  }

  /// Lo que queda por gastar; negativo si se superó.
  double get remaining => monthlyAmount - spent;

  BudgetLevel get level => percent >= 100
      ? BudgetLevel.exceeded
      : percent >= 80
          ? BudgetLevel.warning
          : BudgetLevel.ok;

  factory Budget.fromJson(Map<String, dynamic> json) => Budget(
        categoryId: (json['categoryId'] as num).toInt(),
        categoryName: json['categoryName'] as String,
        monthlyAmount: (json['monthlyAmount'] as num).toDouble(),
        spent: (json['spent'] as num?)?.toDouble() ?? 0,
      );
}

/// Mismos umbrales que los avisos del backend: 80 % y 100 %.
enum BudgetLevel { ok, warning, exceeded }

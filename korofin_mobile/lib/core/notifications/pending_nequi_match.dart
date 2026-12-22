import 'dart:convert';

import '../../models/movement.dart';

/// Un match de parsing de Nequi pendiente de confirmación del usuario: el
/// gasto/ingreso sugerido que todavía no se creó. Se serializa con
/// [encode]/[decode] para poder viajar como payload de una notificación.
class PendingNequiMatch {
  const PendingNequiMatch({
    required this.type,
    required this.amount,
    this.description,
    this.key,
    this.date,
  });

  final MovementType type;
  final double amount;
  final String? description;

  /// Identifica la notificación de Nequi que originó el match, para no
  /// encolar dos veces el mismo movimiento. `null` en payloads antiguos.
  final String? key;

  /// Momento en que Android recibió la notificación (el pago pudo haberse
  /// ofrecido horas después, con la app cerrada). `null` = usar "ahora".
  final DateTime? date;

  /// Borrador para pre-llenar `showTransactionForm`. El `id` es un placeholder
  /// (el movimiento todavía no existe) — el formulario no lo usa para nada
  /// más que decidir si es alta o edición junto con el resto de los campos.
  Movement toMovement() => Movement(
        id: 0,
        type: type,
        amount: amount,
        date: date ?? DateTime.now(),
        description: description,
      );

  String encode() => jsonEncode(<String, dynamic>{
        'type': type.name,
        'amount': amount,
        'description': description,
        'key': key,
        'date': date?.toIso8601String(),
      });

  static PendingNequiMatch? decode(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final Map<String, dynamic> data = jsonDecode(payload) as Map<String, dynamic>;
      final MovementType type = MovementType.values.firstWhere(
        (t) => t.name == data['type'],
        orElse: () => MovementType.expense,
      );
      final num? amount = data['amount'] as num?;
      if (amount == null) return null;
      return PendingNequiMatch(
        type: type,
        amount: amount.toDouble(),
        description: data['description'] as String?,
        key: data['key'] as String?,
        date: DateTime.tryParse(data['date'] as String? ?? ''),
      );
    } on FormatException {
      return null;
    }
  }
}

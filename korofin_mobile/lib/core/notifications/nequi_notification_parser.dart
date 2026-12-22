/// Resultado de parsear el título+cuerpo de una notificación de Nequi.
sealed class NequiParseResult {
  const NequiParseResult();
}

/// La notificación no corresponde a un pago/envío/recibo de plata reconocible
/// (por ejemplo, la vista previa está oculta por la pantalla de bloqueo, un
/// envío fallido, una solicitud de plata, o una notificación de otro tipo).
class NequiIgnored extends NequiParseResult {
  const NequiIgnored();
}

/// Se detectó un ingreso de plata (recibiste, te enviaron, Transfiya, Bre-B).
class NequiIncomeDetected extends NequiParseResult {
  const NequiIncomeDetected({required this.amount, this.description});

  final double amount;

  /// Nombre de quien envió la plata, si la notificación lo trae.
  final String? description;
}

/// Se detectó un egreso de plata (enviaste plata o pagaste algo).
class NequiExpenseDetected extends NequiParseResult {
  const NequiExpenseDetected({required this.amount, this.description});

  /// `0` cuando la notificación no trae el monto (el envío propio).
  final double amount;

  /// Nombre/número de quien recibió la plata o del comercio/servicio pagado,
  /// sugerido como descripción del gasto. `null` si no se pudo extraer.
  final String? description;
}

enum _Kind { income, expense }

class _Rule {
  const _Rule(this.kind, this.pattern);
  final _Kind kind;
  final RegExp pattern;
}

/// Parser puro (sin dependencias de Flutter/Android) de los textos de las
/// notificaciones push de Nequi. Algunos formatos son observados en
/// dispositivos reales y otros son supuestos razonables (ver los tests); un
/// texto desconocido se ignora, nunca se adivina.
///
/// La fecha del movimiento no se parsea del texto: Nequi no la incluye en el
/// push, así que se usa la hora a la que Android recibió la notificación.
class NequiNotificationParser {
  NequiNotificationParser._();

  static final RegExp _lockedScreenTitle = RegExp(
    r'^Nequi:\s*Tienes una nueva notificaci[oó]n$',
    caseSensitive: false,
  );

  /// Textos que mencionan un monto pero NO son un movimiento consumado.
  static final RegExp _notAMovement = RegExp(
    r'no (?:fue|se pudo|pudimos|pudo)|fall[oó]|fallid|rechaz|declin|cancelad|'
    r'error|te pidi[oó]|solicit|recarga',
    caseSensitive: false,
  );

  /// Monto es_CO: miles con punto, decimales con coma, `$` y `COP` opcionales.
  /// "1000" a secas también vale (formato real observado).
  static const String _amount =
      r'(?:COP\s*)?\$?\s*(?<amount>(?:\d{1,3}(?:\.\d{3})+|\d+)(?:,\d{1,2})?)(?:\s*COP)?(?!\d)';

  /// Fin del nombre del destinatario/comercio: coma, "!", un punto seguido de
  /// espacio o fin (así "S.A.S." no se corta a la mitad), un salto de línea,
  /// la frase del saldo, o el final del texto.
  static const String _targetEnd =
      r'(?:\s*[,!;]|\.(?:\s|$)|\s+(?:Tu disponible|Tu saldo|Saldo|Disponible)\b|$)';

  static const String _channel = r'(?:\s+por\s+(?:Transfiya|Bre-?B))?';
  static const String _target = r'(?<target>[^\n]+?)';

  static final List<_Rule> _rules = <_Rule>[
    // --- Ingresos ---
    _rule(_Kind.income, 'Te enviaron\\s*$_amount\\s*por\\s+(?:Transfiya|Bre-?B)'),
    _rule(_Kind.income,
        'Recibiste\\s*$_amount$_channel(?:\\s+de\\s+$_target$_targetEnd)?'),
    _rule(_Kind.income, 'Te lleg[oó]\\s*$_amount(?:\\s+de\\s+$_target$_targetEnd)?'),
    _rule(_Kind.income, '^(?<target>[^\\n\\\$]+?)\\s+te envi[oó]\\s*$_amount'),
    // --- Egresos ---
    _rule(_Kind.expense, '^Enviaste\\s*$_amount$_channel\\s+a\\s+$_target$_targetEnd'),
    _rule(_Kind.expense, '^Enviaste\\s*$_amount'),
    _rule(_Kind.expense,
        '^Transferiste\\s*$_amount(?:\\s+a\\s+$_target$_targetEnd)?'),
    _rule(_Kind.expense, '^Pagaste\\s*$_amount\\s+(?:en|a)\\s+$_target$_targetEnd'),
    _rule(_Kind.expense, '^Pagaste\\s+(?<target>[^\\n\\\$\\d][^\\n]*?)\\s+por\\s*$_amount'),
    _rule(_Kind.expense,
        '^Pago exitoso(?:\\s+de)?\\s*$_amount(?:\\s+(?:en|a)\\s+$_target$_targetEnd)?'),
    _rule(_Kind.expense, '^Compraste\\s*$_amount\\s+en\\s+$_target$_targetEnd'),
    _rule(_Kind.expense,
        '^Env[ií]o exitoso(?:\\s+de)?\\s*$_amount(?:\\s+a\\s+$_target$_targetEnd)?'),
  ];

  static _Rule _rule(_Kind kind, String source) =>
      _Rule(kind, RegExp(source, caseSensitive: false));

  /// Aviso real de Nequi al enviar plata: "Envío exitoso, la plata ya está en
  /// el Nequi destino…". No trae monto ni destinatario.
  static final RegExp _expenseSentNoAmount = RegExp(
    r'^Env[ií]o exitoso',
    caseSensitive: false,
  );

  /// Parsea el título+cuerpo de una notificación de Android y devuelve el
  /// resultado tipado correspondiente. Nunca lanza: un formato desconocido se
  /// devuelve como [NequiIgnored].
  static NequiParseResult parse({required String title, required String body}) {
    final String normalizedTitle = title.trim();
    final String normalizedBody = body.trim();

    if (normalizedBody.isEmpty || _lockedScreenTitle.hasMatch(normalizedTitle)) {
      return const NequiIgnored();
    }

    // Un cuerpo expandido (BigText) puede traer varias líneas; el pago suele
    // estar en una sola. Se prueba línea por línea y, al final, título+cuerpo
    // juntos por si Nequi parte la frase entre ambos.
    final List<String> candidates = <String>[
      for (final String line in normalizedBody.split('\n'))
        if (line.trim().isNotEmpty) line.trim(),
      '$normalizedTitle ${normalizedBody.replaceAll('\n', ' ')}'.trim(),
    ];

    for (final String candidate in candidates) {
      if (_notAMovement.hasMatch(candidate)) continue;
      for (final _Rule rule in _rules) {
        final RegExpMatch? match = rule.pattern.firstMatch(candidate);
        if (match == null) continue;
        final double amount = _parseAmount(match.namedGroup('amount'));
        final String? description = _cleanDescription(_targetOf(match));
        return rule.kind == _Kind.income
            ? NequiIncomeDetected(amount: amount, description: description)
            : NequiExpenseDetected(amount: amount, description: description);
      }
    }

    for (final String candidate in candidates) {
      if (_notAMovement.hasMatch(candidate)) continue;
      if (_expenseSentNoAmount.hasMatch(candidate)) {
        // Monto 0 = desconocido: el usuario lo completa en el formulario.
        return const NequiExpenseDetected(amount: 0);
      }
    }

    return const NequiIgnored();
  }

  /// `namedGroup` lanza si el patrón no define el grupo; no todas las reglas
  /// tienen `target`.
  static String? _targetOf(RegExpMatch match) {
    if (!match.groupNames.contains('target')) return null;
    return match.namedGroup('target');
  }

  /// Los montos de Nequi usan el punto como separador de miles y, cuando hay
  /// centavos, la coma como decimal (ej. "50.000", "172.875,24").
  static double _parseAmount(String? raw) {
    final List<String> parts = (raw ?? '').split(',');
    final String whole = parts.first.replaceAll(RegExp(r'[^\d]'), '');
    final String cents = parts.length > 1 ? parts[1] : '';
    return double.tryParse(cents.isEmpty ? whole : '$whole.$cents') ?? 0;
  }

  /// Limpia el nombre/comercio: espacios, puntuación final y mayúsculas
  /// sostenidas ("CARLOS RAMIREZ" -> "Carlos Ramirez").
  static String? _cleanDescription(String? raw) {
    if (raw == null) return null;
    String text = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    text = text.replaceAll(RegExp(r'[.,;:!\s]+$'), '').trim();
    if (text.isEmpty) return null;
    if (text.length > 60) text = text.substring(0, 60).trim();

    final bool allCaps = text == text.toUpperCase() && text != text.toLowerCase();
    if (allCaps) {
      text = text.split(' ').map((String word) {
        // Siglas con puntos o con dígitos se dejan tal cual.
        if (word.length < 2 || word.contains('.') || word.contains(RegExp(r'\d'))) {
          return word;
        }
        return word[0] + word.substring(1).toLowerCase();
      }).join(' ');
    }
    return text;
  }
}

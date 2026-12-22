import 'package:flutter/services.dart';

import '../../data/formatters.dart';

/// Formatea un monto mientras se escribe: miles con punto y decimales con
/// coma (`24.500,75`), el mismo formato que la locale es_CO.
class AmountInputFormatter extends TextInputFormatter {
  const AmountInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    String raw = newValue.text;
    int cursor = newValue.selection.isValid
        ? newValue.selection.extentOffset.clamp(0, raw.length)
        : raw.length;

    // Backspace sobre un separador de miles: se borra el dígito anterior,
    // si no el texto se reformatearía igual y el borrado parecería ignorado.
    final int removedAt = cursor;
    if (oldValue.text.length - raw.length == 1 &&
        removedAt > 0 &&
        removedAt < oldValue.text.length &&
        oldValue.text[removedAt] == '.' &&
        oldValue.text.replaceRange(removedAt, removedAt + 1, '') == raw) {
      raw = oldValue.text.replaceRange(removedAt - 1, removedAt + 1, '');
      cursor = removedAt - 1;
    } else if (raw.length - oldValue.text.length == 1 &&
        cursor == raw.length &&
        raw.endsWith('.') &&
        !oldValue.text.contains(',')) {
      // El teclado numérico de Android a veces solo ofrece el punto: al final
      // del campo se toma como separador decimal.
      raw = '${raw.substring(0, raw.length - 1)},';
    } else if (raw.length - oldValue.text.length > 1) {
      // Pegado: `1234.56` conserva el significado que ya tenía al parsearse.
      final String decimalized = _dotAsDecimal(raw);
      if (decimalized != raw) {
        raw = decimalized;
        cursor = raw.length;
      }
    }

    final String beforeCursor = _clean(
      raw.substring(0, cursor.clamp(0, raw.length)),
    );
    final String full = _clean(raw);
    final String normalized = _normalize(full);
    final String formatted = _group(normalized);

    final int removed = full.length - normalized.length;
    final int significant = (beforeCursor.length - removed).clamp(
      0,
      normalized.length,
    );
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(
        offset: _offsetForSignificant(formatted, significant),
      ),
    );
  }
}

/// Formatea un texto de monto sin cursor (monto inicial prellenado, pegado).
String formatAmountText(String raw) {
  final String normalized = _normalize(_clean(_dotAsDecimal(raw)));
  return _group(normalized);
}

/// Inversa de [formatAmountText]: lee el `double` de un campo de monto, o
/// `null` si está vacío o no es válido. Mismo resultado que se enviaba antes.
double? parseFormattedAmount(String text) {
  final String trimmed = text.trim();
  return AppFormatters.parseAmount(
    trimmed.endsWith(',') ? trimmed.substring(0, trimmed.length - 1) : trimmed,
  );
}

/// Un único punto seguido de 1 o 2 dígitos es decimal (regla de
/// `AppFormatters.parseAmount`); en los demás casos el punto es de miles.
String _dotAsDecimal(String raw) {
  if (raw.contains(',')) return raw;
  final int dot = raw.indexOf('.');
  if (dot == -1 || dot != raw.lastIndexOf('.')) return raw;
  final int digitsAfter = raw.length - dot - 1;
  if (digitsAfter < 1 || digitsAfter > 2) return raw;
  return raw.replaceRange(dot, dot + 1, ',');
}

/// Deja solo dígitos y la primera coma.
String _clean(String raw) {
  final StringBuffer buffer = StringBuffer();
  bool hasComma = false;
  for (final int unit in raw.codeUnits) {
    if (unit >= 0x30 && unit <= 0x39) {
      buffer.writeCharCode(unit);
    } else if (unit == 0x2C && !hasComma) {
      hasComma = true;
      buffer.write(',');
    }
  }
  return buffer.toString();
}

/// Quita ceros a la izquierda, limita a 2 decimales y completa `,` -> `0,`.
String _normalize(String clean) {
  if (clean.isEmpty) return '';
  final int comma = clean.indexOf(',');
  String integer = comma == -1 ? clean : clean.substring(0, comma);
  String decimals = comma == -1 ? '' : clean.substring(comma + 1);
  integer = integer.replaceFirst(RegExp(r'^0+'), '');
  if (integer.isEmpty && (comma != -1 || clean.isNotEmpty)) integer = '0';
  if (decimals.length > 2) decimals = decimals.substring(0, 2);
  return comma == -1 ? integer : '$integer,$decimals';
}

String _group(String normalized) {
  if (normalized.isEmpty) return '';
  final int comma = normalized.indexOf(',');
  final String integer = comma == -1
      ? normalized
      : normalized.substring(0, comma);
  final String tail = comma == -1 ? '' : normalized.substring(comma);
  final StringBuffer buffer = StringBuffer();
  for (int i = 0; i < integer.length; i++) {
    if (i > 0 && (integer.length - i) % 3 == 0) buffer.write('.');
    buffer.write(integer[i]);
  }
  return '$buffer$tail';
}

/// Posición en [formatted] justo después de [significant] caracteres que no
/// sean separadores de miles.
int _offsetForSignificant(String formatted, int significant) {
  if (significant <= 0) return 0;
  int count = 0;
  for (int i = 0; i < formatted.length; i++) {
    if (formatted[i] != '.') count++;
    if (count == significant) return i + 1;
  }
  return formatted.length;
}

/// Texto de un monto numérico para pre-llenar un campo de dinero ya formateado
/// (`172.875,24`, `50.000`).
String amountFieldText(num amount) =>
    formatAmountText(AppFormatters.amountInput(amount));

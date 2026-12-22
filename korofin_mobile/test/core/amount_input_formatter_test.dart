import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:korofin_mobile/core/format/amount_input_formatter.dart';

TextEditingValue _v(String text, [int? cursor]) => TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: cursor ?? text.length),
    );

/// Simula escribir [typed] carácter a carácter al final del campo.
TextEditingValue _type(String typed) {
  final formatter = AmountInputFormatter();
  TextEditingValue current = TextEditingValue.empty;
  for (final String char in typed.split('')) {
    current = formatter.formatEditUpdate(current, _v(current.text + char));
  }
  return current;
}

void main() {
  group('AmountInputFormatter', () {
    test('agrupa miles al escribir 24500', () {
      expect(_type('24500').text, '24.500');
    });

    test('agrupa varios miles al escribir 1234567', () {
      expect(_type('1234567').text, '1.234.567');
    });

    test('permite decimales con coma', () {
      expect(_type('24500,5').text, '24.500,5');
    });

    test('descarta el tercer decimal', () {
      expect(_type('24500,756').text, '24.500,75');
    });

    test('solo acepta una coma', () {
      expect(_type('12,3,4').text, '12,34');
    });

    test('un punto al final se toma como separador decimal', () {
      expect(_type('24500.5').text, '24.500,5');
    });

    test('pegar 1234,56 lo formatea completo', () {
      final TextEditingValue result = AmountInputFormatter()
          .formatEditUpdate(TextEditingValue.empty, _v('1234,56'));
      expect(result.text, '1.234,56');
    });

    test('vacío y borrado total devuelven vacío', () {
      final formatter = AmountInputFormatter();
      expect(formatter.formatEditUpdate(_v('5'), _v('')).text, '');
      expect(formatter.formatEditUpdate(TextEditingValue.empty, _v('')).text, '');
    });

    test('solo coma queda como 0,', () {
      expect(_type(',').text, '0,');
    });

    test('ignora caracteres no numéricos', () {
      expect(_type('a1b2-3').text, '123');
    });

    test('quita ceros a la izquierda', () {
      expect(_type('007').text, '7');
      expect(_type('0,5').text, '0,5');
    });

    test('borrar en medio conserva el cursor', () {
      // 1.234.567 con el cursor tras el 3 (offset 4); se borra el 3.
      final TextEditingValue result = AmountInputFormatter().formatEditUpdate(
        _v('1.234.567', 4),
        _v('1.24.567', 3),
      );
      expect(result.text, '124.567');
      expect(result.selection.baseOffset, 2);
    });

    test('borrar un punto separador borra el dígito anterior', () {
      final TextEditingValue result = AmountInputFormatter().formatEditUpdate(
        _v('24.500', 3),
        _v('24500', 2),
      );
      expect(result.text, '2.500');
      expect(result.selection.baseOffset, 1);
    });

    test('insertar en medio conserva el cursor', () {
      final TextEditingValue result = AmountInputFormatter().formatEditUpdate(
        _v('1.234', 1),
        _v('19.234', 2),
      );
      expect(result.text, '19.234');
      expect(result.selection.baseOffset, 2);
    });

    test('insertar un dígito que crea un nuevo grupo mueve el cursor', () {
      final TextEditingValue result = AmountInputFormatter().formatEditUpdate(
        _v('999', 3),
        _v('9999', 4),
      );
      expect(result.text, '9.999');
      expect(result.selection.baseOffset, 5);
    });
  });

  group('parseFormattedAmount', () {
    test('ida y vuelta', () {
      for (final double value in <double>[0, 7, 24500, 1234567, 24500.5, 172875.24]) {
        final String text = formatAmountText(
            value == value.truncate() ? value.toStringAsFixed(0) : value.toString().replaceAll('.', ','));
        expect(parseFormattedAmount(text), value);
      }
    });

    test('vacío es null', () {
      expect(parseFormattedAmount(''), isNull);
    });

    test('lee texto agrupado', () {
      expect(parseFormattedAmount('1.234.567,89'), 1234567.89);
      expect(parseFormattedAmount('24.500'), 24500);
    });
  });

  group('formatAmountText', () {
    test('formatea un monto inicial prellenado', () {
      expect(formatAmountText('172875,24'), '172.875,24');
      expect(formatAmountText('50000'), '50.000');
      expect(formatAmountText(''), '');
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:korofin_mobile/core/notifications/nequi_notification_parser.dart';

void main() {
  group('NequiNotificationParser.parse', () {
    group('al recibir dinero (S4.1)', () {
      test('título "¡Te enviaron plata!" detecta ingreso con el monto', () {
        final NequiParseResult result = NequiNotificationParser.parse(
          title: '¡Te enviaron plata!',
          body:
              'Juan Pérez te envió \$50.000. Tu disponible ahora es \$120.000.',
        );
        expect(result, isA<NequiIncomeDetected>());
        expect((result as NequiIncomeDetected).amount, 50000);
      });

      test('título "¡Te llegó una plata!" detecta ingreso con el monto', () {
        final NequiParseResult result = NequiNotificationParser.parse(
          title: '¡Te llegó una plata!',
          body:
              'María Gómez te envió \$15.500. Tu disponible ahora es \$200.000.',
        );
        expect(result, isA<NequiIncomeDetected>());
        expect((result as NequiIncomeDetected).amount, 15500);
      });

      test('formato real "Envío" sin signo pesos ni punto detecta ingreso', () {
        final NequiParseResult result = NequiNotificationParser.parse(
          title: 'Envío',
          body: 'ANUAR MARRIAGA te envió 1000, ¡lo mejor!',
        );
        expect(result, isA<NequiIncomeDetected>());
        expect((result as NequiIncomeDetected).amount, 1000);
      });

      test('formato real "Envío" con miles separados por punto detecta el monto completo', () {
        final NequiParseResult result = NequiNotificationParser.parse(
          title: 'Envío',
          body: 'ANUAR MARRIAGA te envió 25.000, ¡lo mejor!',
        );
        expect(result, isA<NequiIncomeDetected>());
        expect((result as NequiIncomeDetected).amount, 25000);
      });

      test('un ingreso con centavos conserva los decimales', () {
        final NequiParseResult result = NequiNotificationParser.parse(
          title: 'Envío',
          body: 'ANUAR MARRIAGA te envió 172.875,24, ¡lo mejor!',
        );
        expect(result, isA<NequiIncomeDetected>());
        expect((result as NequiIncomeDetected).amount, 172875.24);
      });

      test('mensaje de Transfiya detecta ingreso con el monto', () {
        final NequiParseResult result = NequiNotificationParser.parse(
          title: '¡Te enviaron plata!',
          body:
              '¡Te enviaron \$30.000 por Transfiya! Entra a Nequi para aceptarla.',
        );
        expect(result, isA<NequiIncomeDetected>());
        expect((result as NequiIncomeDetected).amount, 30000);
      });
    });

    group('al enviar dinero (S4.2)', () {
      test('título "¡Envío exitoso!" detecta egreso con el monto', () {
        final NequiParseResult result = NequiNotificationParser.parse(
          title: '¡Envío exitoso!',
          body:
              'Enviaste \$20.000 a Carlos Ramírez. Tu disponible ahora es \$80.000.',
        );
        expect(result, isA<NequiExpenseDetected>());
        final NequiExpenseDetected expense = result as NequiExpenseDetected;
        expect(expense.amount, 20000);
        expect(expense.description, 'Carlos Ramírez');
      });

      test('título "¡Plata enviada!" detecta egreso con el monto y el destinatario', () {
        final NequiParseResult result = NequiNotificationParser.parse(
          title: '¡Plata enviada!',
          body:
              'Enviaste \$5.000 a 3001234567. Tu disponible ahora es \$75.000.',
        );
        expect(result, isA<NequiExpenseDetected>());
        final NequiExpenseDetected expense = result as NequiExpenseDetected;
        expect(expense.amount, 5000);
        expect(expense.description, '3001234567');
      });
    });

    group('envío propio sin monto (formato real)', () {
      test('"Envío exitoso" detecta un egreso con monto desconocido', () {
        final NequiParseResult result = NequiNotificationParser.parse(
          title: 'Tu plata llegó con éxito 💜',
          body: 'Envío exitoso, la plata ya está en el Nequi destino.✈ '
              'Recuerda que no se puede cancelar. Avísale a tu amigo que ya le llegó.✨',
        );
        expect(result, isA<NequiExpenseDetected>());
        final NequiExpenseDetected expense = result as NequiExpenseDetected;
        expect(expense.amount, 0);
        expect(expense.description, isNull);
      });
    });

    group('al pagar algo (S4.3)', () {
      test('título "¡Pago exitoso!" detecta egreso con el monto y el comercio', () {
        final NequiParseResult result = NequiNotificationParser.parse(
          title: '¡Pago exitoso!',
          body:
              'Pagaste \$45.000 en Éxito Envigado. Tu disponible ahora es \$35.000.',
        );
        expect(result, isA<NequiExpenseDetected>());
        final NequiExpenseDetected expense = result as NequiExpenseDetected;
        expect(expense.amount, 45000);
        expect(expense.description, 'Éxito Envigado');
      });

      test('título "¡Compra exitosa!" detecta egreso con el monto y el servicio', () {
        final NequiParseResult result = NequiNotificationParser.parse(
          title: '¡Compra exitosa!',
          body:
              'Pagaste \$12.900 en Netflix. Tu disponible ahora es \$22.100.',
        );
        expect(result, isA<NequiExpenseDetected>());
        final NequiExpenseDetected expense = result as NequiExpenseDetected;
        expect(expense.amount, 12900);
        expect(expense.description, 'Netflix');
      });
    });

    group('pantalla bloqueada (S4, aspectos clave)', () {
      test('sin texto para parsear se ignora', () {
        final NequiParseResult result = NequiNotificationParser.parse(
          title: 'Nequi: Tienes una nueva notificación',
          body: '',
        );
        expect(result, isA<NequiIgnored>());
      });
    });

    // Las redacciones de esta sección son SUPUESTOS razonables (no capturas
    // reales de un dispositivo): cuando Nequi cambie el texto, ajustar acá.
    group('variantes de texto (supuestos)', () {
      NequiParseResult parse(String body, {String title = 'Nequi'}) =>
          NequiNotificationParser.parse(title: title, body: body);

      test('"Recibiste" con Bre-B detecta ingreso y contraparte', () {
        final r = parse('Recibiste \$80.000 por Bre-B de Laura Gómez.');
        expect(r, isA<NequiIncomeDetected>());
        expect((r as NequiIncomeDetected).amount, 80000);
        expect(r.description, 'Laura Gómez');
      });

      test('"Te llegó" con monto detecta ingreso', () {
        final r = parse('Te llegó \$20.000 de Pedro Pérez. Tu disponible es \$1.000.');
        expect(r, isA<NequiIncomeDetected>());
        expect((r as NequiIncomeDetected).amount, 20000);
        expect(r.description, 'Pedro Pérez');
      });

      test('el ingreso directo conserva el nombre de quien envía', () {
        final r = parse('Juan Pérez te envió \$50.000. Tu disponible ahora es \$120.000.');
        expect((r as NequiIncomeDetected).description, 'Juan Pérez');
      });

      test('"Enviaste" por Bre-B detecta egreso con destinatario', () {
        final r = parse('Enviaste \$35.000 por Bre-B a Marta Ríos.');
        expect(r, isA<NequiExpenseDetected>());
        expect((r as NequiExpenseDetected).amount, 35000);
        expect(r.description, 'Marta Ríos');
      });

      test('monto con miles, sufijo COP y sin signo pesos', () {
        final r = parse('Enviaste 1.500.000 COP a Laura.');
        expect((r as NequiExpenseDetected).amount, 1500000);
        expect(r.description, 'Laura');
      });

      test('monto con espacio tras el signo pesos y decimales', () {
        final r = parse('Pagaste \$ 12.345,50 en Rappi.');
        expect((r as NequiExpenseDetected).amount, 12345.5);
        expect(r.description, 'Rappi');
      });

      test('nombres todo en mayúsculas se normalizan', () {
        final r = parse('Enviaste \$20.000 a CARLOS RAMIREZ.');
        expect((r as NequiExpenseDetected).description, 'Carlos Ramirez');
      });

      test('el comercio con puntos internos no se corta y sigue el saldo', () {
        final r = parse('Pagaste \$9.900 en Tienda S.A.S. Tu disponible es \$5.000.');
        expect((r as NequiExpenseDetected).description, 'Tienda S.A.S');
      });

      test('corta el destinatario antes de "Tu disponible" sin puntuación', () {
        final r = parse('Pagaste \$9.900 en Rappi Tu disponible es \$5.000');
        expect((r as NequiExpenseDetected).description, 'Rappi');
      });

      test('"Pago exitoso de" con comercio', () {
        final r = parse('Pago exitoso de \$45.000 en Éxito Envigado.');
        expect((r as NequiExpenseDetected).amount, 45000);
        expect(r.description, 'Éxito Envigado');
      });

      test('pago de factura con el monto al final', () {
        final r = parse('Pagaste tu factura de Claro por \$78.900.');
        expect((r as NequiExpenseDetected).amount, 78900);
        expect(r.description, 'tu factura de Claro');
      });

      test('"Transferiste" detecta egreso', () {
        final r = parse('Transferiste \$200.000 a Bancolombia.');
        expect((r as NequiExpenseDetected).amount, 200000);
        expect(r.description, 'Bancolombia');
      });

      test('"Envío exitoso" con monto y destinatario conserva ambos', () {
        final r = parse('Envío exitoso de \$15.000 a 3001234567.');
        expect((r as NequiExpenseDetected).amount, 15000);
        expect(r.description, '3001234567');
      });

      test('cuerpo expandido de varias líneas: usa la línea con el pago', () {
        final r = parse('Nequi\nPagaste \$7.000 en Juan Valdez.\nGracias por usar Nequi');
        expect((r as NequiExpenseDetected).amount, 7000);
        expect(r.description, 'Juan Valdez');
      });

      test('el pago puede venir en el título y el comercio en el cuerpo', () {
        final r = NequiNotificationParser.parse(
          title: 'Pagaste \$3.500',
          body: 'en Tienda Doña Rosa.',
        );
        expect((r as NequiExpenseDetected).amount, 3500);
      });

      test('un envío fallido se ignora', () {
        expect(parse('No pudimos enviar \$20.000 a Carlos. Intenta de nuevo.'),
            isA<NequiIgnored>());
        expect(parse('Tu pago de \$20.000 en Netflix fue rechazado.'),
            isA<NequiIgnored>());
      });

      test('una solicitud de plata no es un ingreso', () {
        expect(parse('Juan te pidió \$30.000.'), isA<NequiIgnored>());
      });

      test('una recarga (movimiento entre cuentas propias) se ignora', () {
        expect(parse('Tu recarga de \$50.000 fue exitosa.'), isA<NequiIgnored>());
      });
    });

    group('notificaciones no reconocidas', () {
      test('texto sin ninguno de los patrones de Nequi se ignora', () {
        final NequiParseResult result = NequiNotificationParser.parse(
          title: 'Resumen semanal',
          body: 'Revisá tu resumen de gastos de esta semana en Nequi.',
        );
        expect(result, isA<NequiIgnored>());
      });

      test('cuerpo vacío se ignora sin importar el título', () {
        final NequiParseResult result = NequiNotificationParser.parse(
          title: '¡Pago exitoso!',
          body: '',
        );
        expect(result, isA<NequiIgnored>());
      });
    });
  });
}

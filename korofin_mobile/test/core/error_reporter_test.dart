import 'package:flutter_test/flutter_test.dart';
import 'package:korofin_mobile/core/errors/error_reporter.dart';
import 'package:korofin_mobile/core/network/api_exception.dart';

void main() {
  late List<Map<String, dynamic>> sent;
  late bool session;
  late ErrorReporter reporter;

  setUp(() {
    sent = <Map<String, dynamic>>[];
    session = true;
    reporter = ErrorReporter((body) async => sent.add(body),
        hasSession: () => session);
  });

  StackTrace stack(String s) => StackTrace.fromString(s);

  test('manda clase y traza, nunca el mensaje', () async {
    await reporter.report(
        StateError('gasto de 45.000 en Farmacia'), stack('#0 main'));
    expect(sent.single['type'], 'StateError');
    expect(sent.single['stack'], '#0 main');
    expect(sent.single.toString(), isNot(contains('Farmacia')));
  });

  test('sin sesión no manda nada', () async {
    session = false;
    await reporter.report(StateError('x'), stack('#0 a'));
    expect(sent, isEmpty);
  });

  test('un error de la API ya controlado no es un fallo', () async {
    await reporter.report(
        const ApiException(message: 'x', statusCode: 400), stack('#0 a'));
    expect(sent, isEmpty);
  });

  test('no repite el mismo fallo y se detiene en cinco por ejecución',
      () async {
    await reporter.report(StateError('a'), stack('#0 a'));
    await reporter.report(StateError('b'), stack('#0 a'));
    expect(sent, hasLength(1));
    for (int i = 0; i < 20; i++) {
      await reporter.report(StateError('x'), stack('#0 f$i'));
    }
    expect(sent, hasLength(5));
  });

  test('recorta trazas enormes por debajo del límite del backend', () async {
    await reporter.report(StateError('x'), stack('y' * 50000));
    expect((sent.single['stack'] as String).length, lessThan(8000));
  });

  test('si el envío falla, no lanza otro error', () async {
    final r = ErrorReporter((_) async => throw StateError('sin red'),
        hasSession: () => true);
    await r.report(StateError('x'), stack('#0 a'));
  });
}

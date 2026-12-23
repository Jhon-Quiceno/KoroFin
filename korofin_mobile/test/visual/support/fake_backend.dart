import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'fixtures.dart' as fx;

typedef _Handler = Object? Function(RegExpMatch match, RequestOptions options);

class _Route {
  _Route(this.method, String pattern, this.handler)
      : pattern = RegExp('^$pattern\$');
  final String method;
  final RegExp pattern;
  final _Handler handler;
}

/// Backend falso: enruta por método + path a JSON de ejemplo, con las mismas
/// formas de respuesta que usan los repositorios de `lib/data/repositories`.
/// Lo que no está registrado responde 404 y queda en [misses] para que el
/// harness lo avise.
class FakeBackendAdapter implements HttpClientAdapter {
  FakeBackendAdapter({required this.dark}) {
    _register();
  }

  final bool dark;
  final List<_Route> _routes = <_Route>[];
  final Set<String> misses = <String>{};

  void _get(String pattern, _Handler h) => _routes.add(_Route('GET', pattern, h));
  void _any(String method, String pattern, _Handler h) =>
      _routes.add(_Route(method, pattern, h));

  void _register() {
    _get('/actuator/health', (m, o) => <String, dynamic>{'status': 'UP'});

    // Sesión: el bootstrap refresca el token guardado.
    _any('POST', '/api/users/refresh', (m, o) => fx.sessionJson(dark: dark));
    _any('POST', '/api/users/login', (m, o) => fx.sessionJson(dark: dark));
    _any('POST', '/api/users/register', (m, o) => fx.sessionJson(dark: dark));
    _any('POST', '/api/users/logout', (m, o) => <String, dynamic>{});
    _get('/api/users/preferences', (m, o) => <String, dynamic>{
          'theme': dark ? 'DARK' : 'LIGHT',
          'currency': 'COP',
          'language': 'ES',
        });

    // Dashboard / análisis.
    _get('/api/analysis/summary', (m, o) => fx.analysisSummary());
    _get('/api/analysis/recommendations', (m, o) => fx.recommendations);
    _get('/api/analysis/prediction', (m, o) => fx.prediction());

    // Movimientos.
    _get('/api/expenses', (m, o) => fx.page(fx.expenses()));
    _get('/api/incomes', (m, o) => fx.page(fx.incomes()));
    _get('/api/categories', (m, o) {
      final Object? type = o.queryParameters['type'];
      return <Map<String, dynamic>>[
        for (final Map<String, dynamic> c in fx.categories)
          if (type == null || c['type'] == type) c,
      ];
    });

    // Deudas.
    _get('/api/debts', (m, o) => fx.page(fx.debts()));
    _get('/api/debts/(\\d+)', (m, o) {
      final int id = int.parse(m.group(1)!);
      return fx.debts().firstWhere((d) => d['id'] == id);
    });
    _get('/api/debts/(\\d+)/payments', (m, o) => fx.page(fx.debtPayments()));
    _get('/api/debts/(\\d+)/charges', (m, o) => fx.page(fx.debtCharges()));

    // Tarjetas.
    _get('/api/cards', (m, o) => fx.page(fx.cards()));
    _get('/api/cards/(\\d+)', (m, o) {
      final int id = int.parse(m.group(1)!);
      return fx.cards().firstWhere((c) => c['id'] == id);
    });
    _get('/api/cards/(\\d+)/movements', (m, o) => fx.page(fx.cardMovements()));
    _get('/api/cards/(\\d+)/movements/(\\d+)/installments',
        (m, o) => fx.installments());

    // Cuentas y ahorros.
    _get('/api/accounts', (m, o) => fx.page(fx.accounts()));
    _get('/api/accounts/(\\d+)', (m, o) {
      final int id = int.parse(m.group(1)!);
      return fx.accounts().firstWhere((a) => a['id'] == id);
    });
    _get('/api/accounts/(\\d+)/movements',
        (m, o) => fx.page(fx.accountMovements()));

    _get('/api/budgets', (m, o) => fx.budgets);

    // Servicios recurrentes.
    _get('/api/recurring', (m, o) => fx.page(fx.recurring()));

    // Notificaciones.
    _get('/api/notifications', (m, o) => fx.page(fx.notifications()));
    _get('/api/notifications/unread-count', (m, o) => 3);
    _get('/api/notifications/preferences', (m, o) => fx.notificationPreferences);

    // Asistente de IA.
    _get('/api/ai/chat/history', (m, o) => fx.page(fx.chatHistory()));
    _get('/api/ai/chat/usage', (m, o) => fx.aiUsage);
    _get('/api/ai/insights', (m, o) => fx.insight());
    _get('/api/ai/providers/status', (m, o) => fx.aiProviders);

    // Reportes.
    _get('/api/reports/monthly', (m, o) => fx.monthlyReport());
    _get('/api/reports/movements', (m, o) => fx.reportMovements());
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final String path = options.path.split('?').first;
    for (final _Route route in _routes) {
      if (route.method != options.method.toUpperCase()) continue;
      final RegExpMatch? match = route.pattern.firstMatch(path);
      if (match == null) continue;
      return _json(route.handler(match, options), 200);
    }
    misses.add('${options.method} $path');
    return _json(<String, dynamic>{'message': 'sin ruta en el harness'}, 404);
  }

  ResponseBody _json(Object? body, int status) => ResponseBody.fromString(
        jsonEncode(body),
        status,
        headers: <String, List<String>>{
          Headers.contentTypeHeader: <String>[Headers.jsonContentType],
        },
      );

  @override
  void close({bool force = false}) {}
}

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../network/api_exception.dart';
import '../providers.dart';

/// Envía al backend propio los fallos inesperados de la app, para enterarse de
/// ellos sin esperar a que alguien los cuente.
///
/// Solo viajan la clase de la excepción y la traza: **nunca** el mensaje, que
/// podría incluir montos o descripciones. Sin sesión no se envía nada, los
/// errores de red ya controlados ([ApiException]) no cuentan como fallos, y un
/// mismo fallo se manda una sola vez por ejecución.
class ErrorReporter {
  ErrorReporter(this._send, {required this.hasSession});

  /// Versión con acceso al cliente HTTP y a la sesión de [container].
  factory ErrorReporter.of(ProviderContainer container) => ErrorReporter(
        (body) => container
            .read(apiClientProvider)
            .post('/api/client-errors', body: body),
        hasSession: () => container.read(accessTokenProvider) != null,
      );

  final Future<void> Function(Map<String, dynamic> body) _send;
  final bool Function() hasSession;

  static const int _maxPerRun = 5;
  static const int _maxStackLines = 40;
  static const int _maxStackLength = 6000;

  final Set<String> _seen = <String>{};

  /// Se suma a los manejadores que ya existan: la consola y la pantalla roja de
  /// depuración siguen funcionando igual.
  void install() {
    final FlutterExceptionHandler? previous = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      previous?.call(details);
      unawaited(report(details.exception, details.stack));
    };
    final previousPlatform = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      unawaited(report(error, stack));
      return previousPlatform?.call(error, stack) ?? false;
    };
  }

  Future<void> report(Object error, StackTrace? stack) async {
    if (error is ApiException) return;
    try {
      final String type = error.runtimeType.toString();
      String trace =
          (stack?.toString() ?? '').split('\n').take(_maxStackLines).join('\n');
      if (trace.length > _maxStackLength) {
        trace = trace.substring(0, _maxStackLength);
      }
      if (!hasSession() || _seen.length >= _maxPerRun) return;
      if (!_seen.add('$type\n$trace')) return;
      await _send(<String, dynamic>{
        'type': type.length > 120 ? type.substring(0, 120) : type,
        'stack': trace,
        'appVersion': AppConfig.appVersion,
        'platform': defaultTargetPlatform.name,
      });
    } catch (_) {
      // Reportar un fallo nunca debe provocar otro.
    }
  }
}

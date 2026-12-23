import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accounts/accounts_controller.dart';
import '../ai/ai_controller.dart';
import '../budgets/budgets_controller.dart';
import '../cards/cards_controller.dart';
import '../categories/categories_controller.dart';
import '../dashboard/dashboard_controller.dart';
import '../debts/debts_controller.dart';
import '../movements/movements_controller.dart';
import '../notifications/notifications_controller.dart';
import '../offline_queue/offline_queue_controller.dart';
import '../preferences/preferences_controller.dart';
import '../recurring/recurring_controller.dart';
import '../reports/report_controller.dart';

/// Providers que guardan datos de la cuenta del usuario. Cuando la sesión
/// termina o cambia de dueño, todos se reinician: si no, el siguiente usuario
/// del mismo teléfono vería un instante (o para siempre, en un provider que no
/// se reconstruye) los datos del anterior.
///
/// MANTENIMIENTO: un provider nuevo con datos por usuario va acá. El test
/// `session_reset_test.dart` escanea `lib/state/**` y falla si encuentra un
/// provider declarado que no esté en este mapa ni en
/// [sessionIndependentProviders].
final Map<String, ProviderOrFamily> sessionDataProviders =
    <String, ProviderOrFamily>{
  'accountsProvider': accountsProvider,
  'accountDetailProvider': accountDetailProvider,
  'aiUsageProvider': aiUsageProvider,
  'aiProvidersStatusProvider': aiProvidersStatusProvider,
  'latestInsightProvider': latestInsightProvider,
  'assistantProvider': assistantProvider,
  'budgetsProvider': budgetsProvider,
  'cardsProvider': cardsProvider,
  'cardDetailProvider': cardDetailProvider,
  'cardInstallmentsProvider': cardInstallmentsProvider,
  'categoriesProvider': categoriesProvider,
  'dashboardProvider': dashboardProvider,
  'debtsProvider': debtsProvider,
  'debtDetailProvider': debtDetailProvider,
  'movementsProvider': movementsProvider,
  'notificationsProvider': notificationsProvider,
  'unreadCountProvider': unreadCountProvider,
  'notificationPreferencesProvider': notificationPreferencesProvider,
  'offlineQueueControllerProvider': offlineQueueControllerProvider,
  'userPreferencesProvider': userPreferencesProvider,
  'recurringPaymentsProvider': recurringPaymentsProvider,
  'selectedReportMonthProvider': selectedReportMonthProvider,
  'reportProvider': reportProvider,
  'reportTrendProvider': reportTrendProvider,
};

/// Providers declarados en `lib/state/**` que NO guardan datos de una cuenta y
/// por eso no se reinician con la sesión. Cada exclusión lleva su motivo.
const Map<String, String> sessionIndependentProviders = <String, String>{
  // Repositorios y derivados: sin estado propio (envuelven el ApiClient).
  'accountRepositoryProvider': 'repositorio sin estado',
  'authRepositoryProvider': 'repositorio sin estado',
  'statementRepositoryProvider': 'repositorio sin estado',
  'reportRepositoryProvider': 'repositorio sin estado',
  'recurringPaymentRepositoryProvider': 'repositorio sin estado',
  'budgetRepositoryProvider': 'repositorio sin estado',
  'cardRepositoryProvider': 'repositorio sin estado',
  'notificationRepositoryProvider': 'repositorio sin estado',
  'userRepositoryProvider': 'repositorio sin estado',
  'analysisRepositoryProvider': 'repositorio sin estado',
  'debtRepositoryProvider': 'repositorio sin estado',
  'aiRepositoryProvider': 'repositorio sin estado',
  'categoryRepositoryProvider': 'repositorio sin estado',
  'expenseRepositoryProvider': 'repositorio sin estado',
  'incomeRepositoryProvider': 'repositorio sin estado',
  'offlineQueueRepositoryProvider': 'repositorio sin estado',
  '_offlineExpenseRepositoryProvider': 'repositorio sin estado',
  '_offlineIncomeRepositoryProvider': 'repositorio sin estado',
  'anyAiProviderConfiguredProvider': 'derivado de aiProvidersStatusProvider',
  // La sesión misma y estado del dispositivo.
  'authControllerProvider': 'es quien dispara el reinicio',
  'lockRepositoryProvider': 'bloqueo de la app: pertenece al dispositivo',
  'lockClockProvider': 'reloj inyectable',
  'lockControllerProvider': 'bloqueo de la app: pertenece al dispositivo',
  'nequiPermissionStatusProvider': 'permiso del sistema, no de la cuenta',
  'nequiOverlayStatusProvider': 'permiso del sistema, no de la cuenta',
  'nequiBatteryStatusProvider': 'permiso del sistema, no de la cuenta',
  'nequiCaptureControllerProvider':
      'notificaciones del teléfono, no de la cuenta; reiniciarlo relanza el '
          'listener nativo',
};

/// Reinicia todos los providers con datos de usuario. Idempotente.
///
/// Recibe el [ProviderContainer] y no un `Ref`: invalidar con el `ref` del
/// `AuthController` lo haría "depender" de providers que a su vez dependen de
/// él (p. ej. la cola offline) y Riverpod lo rechaza como dependencia circular.
void resetSessionData(ProviderContainer container) {
  for (final ProviderOrFamily provider in sessionDataProviders.values) {
    container.invalidate(provider);
  }
}

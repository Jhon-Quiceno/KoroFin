// Harness de capturas visuales: dibuja cada pantalla de la app, en claro y en
// oscuro, y guarda un PNG por pantalla en build/visual/<light|dark>/.
//
//   KOROFIN_VISUAL=1 flutter test test/visual
//
// Sin la variable de entorno la suite se salta (no ralentiza `flutter test`).
// Después: python tool/visual/make_sheets.py

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:korofin_mobile/models/movement.dart';
import 'package:korofin_mobile/screens/dashboard/dashboard_screen.dart';
import 'package:korofin_mobile/screens/debts_hub/debt_detail_screen.dart';
import 'package:korofin_mobile/screens/accounts/account_detail_screen.dart';
import 'package:korofin_mobile/screens/accounts/account_form_sheet.dart';
import 'package:korofin_mobile/screens/accounts/accounts_screen.dart';
import 'package:korofin_mobile/screens/budgets/budget_form_sheet.dart';
import 'package:korofin_mobile/screens/budgets/budgets_screen.dart';
import 'package:korofin_mobile/screens/debts_hub/credit_card_detail_screen.dart';
import 'package:korofin_mobile/screens/debts_hub/debts_hub_screen.dart';
import 'package:korofin_mobile/screens/debts_hub/new_card_sheet.dart';
import 'package:korofin_mobile/screens/debts_hub/new_debt_sheet.dart';
import 'package:korofin_mobile/screens/debts_hub/new_subscription_sheet.dart';
import 'package:korofin_mobile/screens/movements/movements_screen.dart';
import 'package:korofin_mobile/screens/movements/transaction_form_sheet.dart';
import 'package:korofin_mobile/screens/quick_add/quick_add_sheet.dart';
import 'package:korofin_mobile/screens/reports/export_sheet.dart';
import 'package:korofin_mobile/screens/reports/reports_screen.dart';
import 'package:korofin_mobile/screens/shell/splash_screen.dart';
import 'package:korofin_mobile/theme/app_theme.dart';

import 'support/visual_harness.dart';

typedef _Action = Future<void> Function(WidgetTester tester, VisualApp app);

class _Shot {
  const _Shot(
    this.name, {
    this.location,
    this.action,
    this.authenticated = true,
    this.lockEnabled = false,
  });

  final String name;

  /// Ruta a la que se navega tras montar la app (`null`: se queda donde cae).
  final String? location;

  /// Interacción previa a la captura (cambiar de pestaña, abrir un sheet...).
  final _Action? action;
  final bool authenticated;
  final bool lockEnabled;
}

BuildContext _contextOf(WidgetTester tester, Type screen) =>
    tester.element(find.byType(screen).first);

Future<void> _openSheet(
  WidgetTester tester,
  Type screen,
  Future<void> Function(BuildContext context) open,
) async {
  unawaited(open(_contextOf(tester, screen)));
  await pumpFor(tester, const Duration(milliseconds: 900));
}

Future<void> _switchMovementsTab(WidgetTester tester, int index) async {
  final TabBarView view = tester.widget<TabBarView>(find.byType(TabBarView));
  final TabController controller = view.controller ??
      DefaultTabController.of(tester.element(find.byType(TabBarView)));
  controller.animateTo(index);
  await pumpFor(tester, const Duration(milliseconds: 900));
}

Future<void> _pushOnHub(WidgetTester tester, Widget screen) async {
  unawaited(Navigator.of(_contextOf(tester, DebtsHubScreen)).push(
    MaterialPageRoute<void>(builder: (_) => screen),
  ));
  await pumpFor(tester, const Duration(milliseconds: 1500));
}

final List<_Shot> _shots = <_Shot>[
  // Sesión
  const _Shot('login', authenticated: false),
  _Shot('register',
      authenticated: false,
      location: '/register'),
  const _Shot('lock', lockEnabled: true),

  // Pestañas principales
  const _Shot('home', location: '/home'),
  _Shot('home-scroll',
      location: '/home',
      action: (t, a) async => scrollDown(t, 600)),
  const _Shot('movements-gastos', location: '/movements'),
  _Shot('movements-ingresos',
      location: '/movements', action: (t, a) => _switchMovementsTab(t, 1)),
  const _Shot('debts-deudas', location: '/debts?tab=0'),
  const _Shot('debts-tarjetas', location: '/debts?tab=1'),
  const _Shot('debts-servicios', location: '/debts?tab=2'),
  _Shot('debt-detail',
      location: '/debts?tab=0',
      action: (t, a) => _pushOnHub(t, const DebtDetailScreen(debtId: 1))),
  _Shot('card-detail',
      location: '/debts?tab=1',
      action: (t, a) => _pushOnHub(t, const CreditCardDetailScreen(cardId: 1))),
  const _Shot('assistant', location: '/assistant'),

  const _Shot('accounts', location: '/accounts'),
  const _Shot('budgets', location: '/budgets'),
  _Shot('sheet-new-budget',
      location: '/budgets',
      action: (t, a) => _openSheet(t, BudgetsScreen, (c) => showBudgetForm(c))),
  _Shot('account-detail',
      location: '/debts?tab=0',
      action: (t, a) => _pushOnHub(t, const AccountDetailScreen(accountId: 2))),

  // Pantallas secundarias
  const _Shot('notifications', location: '/notifications'),
  const _Shot('settings', location: '/settings'),
  _Shot('settings-scroll',
      location: '/settings',
      action: (t, a) async => scrollDown(t, 700)),
  const _Shot('nequi-capture', location: '/settings/nequi-capture'),
  const _Shot('categories', location: '/categories'),
  const _Shot('import-statement', location: '/import-statement'),
  const _Shot('reports', location: '/reports'),
  _Shot('reports-scroll',
      location: '/reports',
      action: (t, a) async => scrollDown(t, 600)),
  const _Shot('receipt-scan', location: '/receipt-scan'),

  // Hojas modales abiertas sobre su pantalla
  _Shot('sheet-export',
      location: '/reports',
      action: (t, a) => _openSheet(t, ReportsScreen,
          (c) => showExportSheet(c, month: DateTime(2026, 12)))),
  _Shot('sheet-new-expense',
      location: '/movements',
      action: (t, a) => _openSheet(
            t,
            MovementsScreen,
            (c) => showTransactionForm(c, type: MovementType.expense),
          )),
  _Shot('sheet-new-income',
      location: '/movements',
      action: (t, a) => _openSheet(
            t,
            MovementsScreen,
            (c) => showTransactionForm(c, type: MovementType.income),
          )),
  _Shot('sheet-new-account',
      location: '/accounts',
      action: (t, a) =>
          _openSheet(t, AccountsScreen, (c) => showAccountForm(c))),
  _Shot('sheet-new-debt',
      location: '/debts?tab=0',
      action: (t, a) =>
          _openSheet(t, DebtsHubScreen, (c) => showNewDebtSheet(c))),
  _Shot('sheet-new-card',
      location: '/debts?tab=1',
      action: (t, a) =>
          _openSheet(t, DebtsHubScreen, (c) => showNewCardSheet(c))),
  _Shot('sheet-new-subscription',
      location: '/debts?tab=2',
      action: (t, a) =>
          _openSheet(t, DebtsHubScreen, (c) => showNewSubscriptionSheet(c))),
  _Shot('sheet-quick-add',
      location: '/home',
      action: (t, a) {
        final WidgetRef ref = liveRef(t);
        return _openSheet(
            t, DashboardScreen, (c) => showQuickAddSheet(c, ref));
      }),
];

String _fileName(int index, String name) =>
    '${(index + 1 + _splashCount).toString().padLeft(2, '0')}-$name';

/// El splash ocupa los primeros números; el resto sigue en orden.
const int _splashCount = 3;

Future<void> _captureSplash(
  WidgetTester tester, {
  required bool dark,
  required String name,
  required Duration wait,
  required GlobalKey key,
}) async {
  tester.view.physicalSize = kPhysicalSize;
  tester.view.devicePixelRatio = kPixelRatio;
  await tester.pumpWidget(RepaintBoundary(
    key: key,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: const SplashScreen(),
    ),
  ));
  await pumpFor(tester, wait);
  await captureBoundary(tester, key, dark: dark, name: name);
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 1));
}

FlutterExceptionHandler? _originalOnError;

/// Las aserciones de layout (overflow, ListTile sobre DecoratedBox...) no
/// deben impedir la captura: son justo lo que se quiere ver. Se juntan y se
/// imprimen como avisos al final de cada pantalla.
List<String> _collectFrameworkErrors() {
  final List<String> collected = <String>[];
  _originalOnError = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    final String text = details.exceptionAsString().split('\n').first;
    collected.add(text);
  };
  return collected;
}

void _restoreFrameworkErrors() {
  if (_originalOnError != null) FlutterError.onError = _originalOnError;
  _originalOnError = null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    if (!kVisualEnabled) return;
    await initializeDateFormatting('es_CO');
    await initializeDateFormatting('es');
    await loadVisualFonts();
    for (final String mode in <String>['light', 'dark']) {
      final Directory dir = Directory('$kOutputDir/$mode');
      if (dir.existsSync()) {
        for (final FileSystemEntity f in dir.listSync()) {
          if (f is File && f.path.endsWith('.png')) f.deleteSync();
        }
      }
    }
  });

  for (final bool dark in <bool>[false, true]) {
    final String mode = dark ? 'dark' : 'light';

    group('visual $mode', () {
      testWidgets('splash', (tester) async {
        addTearDown(tester.view.reset);
        final GlobalKey key = GlobalKey();
        await _captureSplash(tester,
            dark: dark,
            name: '01-splash',
            wait: const Duration(milliseconds: 500),
            key: key);
        await _captureSplash(tester,
            dark: dark,
            name: '02-splash-despertando',
            wait: SplashScreen.hintDelay + const Duration(seconds: 1),
            key: key);
        await _captureSplash(tester,
            dark: dark,
            name: '03-splash-espera-larga',
            wait: SplashScreen.longWaitDelay + const Duration(seconds: 1),
            key: key);
      }, skip: !kVisualEnabled);

      for (int i = 0; i < _shots.length; i++) {
        final _Shot shot = _shots[i];
        testWidgets(shot.name, (tester) async {
          addTearDown(tester.view.reset);
          final List<String> warnings = _collectFrameworkErrors();
          addTearDown(_restoreFrameworkErrors);
          final VisualApp app = await pumpVisualApp(
            tester,
            dark: dark,
            authenticated: shot.authenticated,
            lockEnabled: shot.lockEnabled,
          );
          if (shot.location != null) {
            await goTo(tester, app, shot.location!);
          }
          if (shot.action != null) await shot.action!(tester, app);
          await capture(tester, app,
              dark: dark, name: _fileName(i, shot.name));
          if (app.adapter.misses.isNotEmpty) {
            // ignore: avoid_print
            print('[visual] ${shot.name}: rutas sin respuesta en el fake: '
                '${app.adapter.misses.join(', ')}');
          }
          await disposeVisualApp(tester, app);
          _restoreFrameworkErrors();
          for (final String w in warnings.toSet()) {
            // ignore: avoid_print
            print('[visual] AVISO ${shot.name}: $w');
          }
        }, skip: !kVisualEnabled, timeout: const Timeout(Duration(minutes: 2)));
      }
    });
  }
}

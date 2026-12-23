// Datos de ejemplo del harness visual: en español, COP, coherentes entre sí
// y con el diseño de Stitch. Las fechas son relativas a "hoy" para que
// "vence en 2 días" siga siendo verdad cuando se corre el harness.

String _date(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime _today() {
  final DateTime n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

DateTime _ago(int days) => _today().subtract(Duration(days: days));
DateTime _ahead(int days) => _today().add(Duration(days: days));
String _stamp(int hoursAgo) =>
    DateTime.now().subtract(Duration(hours: hoursAgo)).toIso8601String();

Map<String, dynamic> userJson({required bool dark}) => <String, dynamic>{
      'id': 1,
      'name': 'Jhon Quiceno',
      'email': 'jhon.quiceno@korofin.app',
      'theme': dark ? 'DARK' : 'LIGHT',
      'currency': 'COP',
      'language': 'ES',
    };

Map<String, dynamic> sessionJson({required bool dark}) => <String, dynamic>{
      'accessToken': 'visual-access',
      'refreshToken': 'visual-refresh',
      'expiresIn': 900,
      'user': userJson(dark: dark),
    };

Map<String, dynamic> page(List<Map<String, dynamic>> content) =>
    <String, dynamic>{
      'content': content,
      'number': 0,
      'size': content.length,
      'totalElements': content.length,
      'totalPages': 1,
      'last': true,
    };

// --- Categorías -------------------------------------------------------------

const List<Map<String, dynamic>> categories = <Map<String, dynamic>>[
  {'id': 1, 'name': 'Alimentación', 'type': 'EXPENSE'},
  {'id': 2, 'name': 'Renta', 'type': 'EXPENSE'},
  {'id': 3, 'name': 'Entretenimiento', 'type': 'EXPENSE'},
  {'id': 4, 'name': 'Transporte', 'type': 'EXPENSE'},
  {'id': 5, 'name': 'Salud', 'type': 'EXPENSE'},
  {'id': 6, 'name': 'Educación', 'type': 'EXPENSE'},
  {'id': 7, 'name': 'Salario', 'type': 'INCOME'},
  {'id': 8, 'name': 'Freelance', 'type': 'INCOME'},
  {'id': 9, 'name': 'Inversiones', 'type': 'INCOME'},
];

// --- Movimientos ------------------------------------------------------------

List<Map<String, dynamic>> expenses() => <Map<String, dynamic>>[
      _expense(1, 125500, 'Cena Restaurante', 1, 'Alimentación', 0, 'CREDIT_CARD'),
      _expense(2, 240000, 'Supermercado', 1, 'Alimentación', 1, 'DEBIT_CARD'),
      _expense(3, 60000, 'Gasolina', 4, 'Transporte', 2, 'CASH'),
      _expense(4, 15990, 'Suscripción Cine', 3, 'Entretenimiento', 3, 'CREDIT_CARD'),
      _expense(5, 1200000, 'Arriendo apartamento', 2, 'Renta', 4, 'TRANSFER'),
      _expense(6, 34900, 'Farmacia', 5, 'Salud', 5, 'DEBIT_CARD'),
      _expense(7, 48000, 'Domicilio almuerzo', 1, 'Alimentación', 6, 'CREDIT_CARD'),
    ];

Map<String, dynamic> _expense(int id, num amount, String description,
        int categoryId, String category, int daysAgo, String method) =>
    <String, dynamic>{
      'id': id,
      'amount': amount,
      'description': description,
      'date': _date(_ago(daysAgo)),
      'categoryId': categoryId,
      'categoryName': category,
      'paymentMethod': method,
    };

List<Map<String, dynamic>> incomes() => <Map<String, dynamic>>[
      _income(101, 4200000, 'Salario mensual', 7, 'Salario', 1),
      _income(102, 650000, 'Proyecto de diseño web', 8, 'Freelance', 3),
      _income(103, 85000, 'Reembolso de viaje', 8, 'Freelance', 5),
      _income(104, 12400, 'Rendimientos CDT', 9, 'Inversiones', 7),
      _income(105, 320000, 'Venta de bicicleta', 8, 'Freelance', 9),
    ];

Map<String, dynamic> _income(
        int id, num amount, String description, int categoryId, String category, int daysAgo) =>
    <String, dynamic>{
      'id': id,
      'amount': amount,
      'description': description,
      'date': _date(_ago(daysAgo)),
      'categoryId': categoryId,
      'categoryName': category,
    };

// --- Análisis / reportes ----------------------------------------------------

List<Map<String, dynamic>> topCategories() => <Map<String, dynamic>>[
      {'categoryId': 1, 'categoryName': 'Alimentación', 'total': 3248},
      {'categoryId': 2, 'categoryName': 'Renta', 'total': 3248},
      {'categoryId': 3, 'categoryName': 'Entretenimiento', 'total': 1624},
    ];

List<Map<String, dynamic>> monthlySeries() {
  final DateTime now = DateTime.now();
  const List<List<num>> values = <List<num>>[
    [9800, 7400],
    [10200, 8900],
    [9600, 7100],
    [11300, 9500],
    [10900, 7800],
    [12400, 8120],
  ];
  return <Map<String, dynamic>>[
    for (int i = 0; i < values.length; i++)
      () {
        final DateTime m = DateTime(now.year, now.month - (values.length - 1 - i));
        return <String, dynamic>{
          'periodYear': m.year,
          'periodMonth': m.month,
          'income': values[i][0],
          'expense': values[i][1],
        };
      }(),
  ];
}

Map<String, dynamic> analysisSummary() {
  final DateTime now = DateTime.now();
  return <String, dynamic>{
    'periodYear': now.year,
    'periodMonth': now.month,
    'totalIncome': 12400,
    'totalExpense': 8120,
    'totalSavings': 248500,
    'savingsRate': 34.5,
    'savedInAccounts': 300000,
    'topExpenseCategories': topCategories(),
    'monthlySeries': monthlySeries(),
  };
}

Map<String, dynamic> monthlyReport() {
  final DateTime now = DateTime.now();
  return <String, dynamic>{
    'periodYear': now.year,
    'periodMonth': now.month,
    'totalIncome': 12400,
    'totalExpense': 8120,
    'totalSavings': 4280,
    'savingsRate': 34.5,
    'savedInAccounts': 300000,
    'topExpenseCategories': topCategories(),
  };
}

List<Map<String, dynamic>> reportMovements() => <Map<String, dynamic>>[
      for (final Map<String, dynamic> e in expenses())
        {...e, 'type': 'EXPENSE'},
      for (final Map<String, dynamic> i in incomes())
        {...i, 'type': 'INCOME'},
    ];

const List<Map<String, dynamic>> recommendations = <Map<String, dynamic>>[
  {
    'title': 'Gastas más en restaurantes',
    'message':
        'Tus gastos en Alimentación subieron 18 % frente al mes pasado. Cocinar en casa dos días más a la semana te ahorraría cerca de \$90.000.',
  },
  {
    'title': 'Pago de tarjeta próximo',
    'message':
        'La Tarjeta de Crédito Platinum vence en 2 días. Págala a tiempo para evitar intereses de mora.',
  },
  {
    'title': 'Buen ritmo de ahorro',
    'message': 'Estás ahorrando el 34,5 % de tus ingresos. Sigue así para llegar a tu meta de fondo de emergencia.',
  },
];

Map<String, dynamic> prediction() {
  final DateTime now = DateTime.now();
  final int daysInMonth = DateTime(now.year, now.month + 1, 0).day;
  return <String, dynamic>{
    'currentExpense': 8120,
    'averageDailyExpense': 290,
    'projectedExpense': 9400,
    'daysElapsed': now.day,
    'daysInMonth': daysInMonth,
  };
}

Map<String, dynamic> insight() => <String, dynamic>{
      'content':
          'Tu puntaje de salud financiera es 78/100. Tus ingresos cubren cómodamente tus gastos fijos, pero el 40 % de lo que gastas se va en Renta y otro 40 % en Alimentación. Reducir un poco los domicilios te acercaría a 85.',
      'providerName': 'Gemini',
      'createdAt': _stamp(3),
    };

// --- Deudas -----------------------------------------------------------------

const List<Map<String, dynamic>> budgets = <Map<String, dynamic>>[
  {
    'categoryId': 1,
    'categoryName': 'Alimentación',
    'monthlyAmount': 800000,
    'spent': 690000,
  },
  {
    'categoryId': 2,
    'categoryName': 'Entretenimiento',
    'monthlyAmount': 150000,
    'spent': 182000,
  },
  {
    'categoryId': 3,
    'categoryName': 'Transporte',
    'monthlyAmount': 300000,
    'spent': 60000,
  },
];

List<Map<String, dynamic>> accounts() => <Map<String, dynamic>>[
      {
        'id': 1,
        'name': 'Cuenta de nómina',
        'type': 'BANK',
        'bank': 'Bancolombia',
        'lastFour': '4821',
        'currentBalance': 2350000,
        'archived': false,
      },
      {
        'id': 2,
        'name': 'Viaje a San Andrés',
        'type': 'SAVINGS',
        'bank': 'Nu',
        'currentBalance': 1200000,
        'targetAmount': 3000000,
        'targetDate': _date(_ahead(180)),
        'archived': false,
      },
      {
        'id': 3,
        'name': 'Billetera',
        'type': 'CASH',
        'currentBalance': 85000,
        'archived': false,
      },
    ];

List<Map<String, dynamic>> accountMovements() => <Map<String, dynamic>>[
      {
        'id': 3,
        'type': 'TRANSFER_IN',
        'amount': 300000,
        'date': _date(_ago(2)),
        'description': 'Ahorro de la quincena',
      },
      {
        'id': 2,
        'type': 'WITHDRAWAL',
        'amount': 100000,
        'date': _date(_ago(6)),
        'description': 'Reserva del hotel',
      },
      {
        'id': 1,
        'type': 'ADJUSTMENT_IN',
        'amount': 1000000,
        'date': _date(_ago(20)),
        'description': 'Saldo inicial',
      },
    ];

List<Map<String, dynamic>> debts() => <Map<String, dynamic>>[
      {
        'id': 1,
        'name': 'Tarjeta de Crédito Platinum',
        'totalAmount': 600000,
        'remainingAmount': 145000,
        'interestRate': 2.1,
        'dueDate': _date(_ahead(2)),
      },
      {
        'id': 2,
        'name': 'Préstamo Personal Auto',
        'totalAmount': 1800000,
        'remainingAmount': 1200000,
        'interestRate': 1.8,
        'dueDate': _date(_ahead(12)),
      },
      {
        'id': 3,
        'name': 'Crédito Educativo ICETEX',
        'totalAmount': 8500000,
        'remainingAmount': 5100000,
        'interestRate': 0.9,
        'dueDate': _date(_ahead(21)),
      },
      {
        'id': 4,
        'name': 'Préstamo a Carlos',
        'totalAmount': 300000,
        'remainingAmount': 150000,
        'dueDate': _date(_ahead(30)),
      },
      {
        'id': 5,
        'name': 'Financiación Moto',
        'totalAmount': 6000000,
        'remainingAmount': 3900000,
        'interestRate': 1.5,
        'dueDate': _date(_ahead(8)),
      },
    ];

List<Map<String, dynamic>> debtPayments() => <Map<String, dynamic>>[
      {'id': 1, 'amount': 150000, 'paymentDate': _date(_ago(5)), 'note': 'Cuota de la quincena'},
      {'id': 2, 'amount': 150000, 'paymentDate': _date(_ago(35)), 'note': 'Cuota del mes anterior'},
      {'id': 3, 'amount': 80000, 'paymentDate': _date(_ago(65)), 'note': 'Abono extra'},
      {'id': 4, 'amount': 150000, 'paymentDate': _date(_ago(95))},
    ];

List<Map<String, dynamic>> debtCharges() => <Map<String, dynamic>>[
      {'id': 1, 'amount': 18500, 'chargeDate': _date(_ago(20)), 'description': 'Intereses de mora'},
      {'id': 2, 'amount': 45000, 'chargeDate': _date(_ago(50)), 'description': 'Seguro de vida deudor'},
      {'id': 3, 'amount': 12000, 'chargeDate': _date(_ago(80)), 'description': 'Cuota de manejo'},
    ];

// --- Tarjetas ---------------------------------------------------------------

List<Map<String, dynamic>> cards() => <Map<String, dynamic>>[
      {
        'id': 1,
        'name': 'Platinum',
        'bank': 'Bancolombia',
        'franchise': 'VISA',
        'creditLimit': 8000000,
        'monthlyRate': 2.1,
        'cutoffDay': 15,
        'paymentDueDay': 30,
        'currentBalance': 2350000,
        'availableCredit': 5650000,
        'lastCutoffDate': _date(_ago(9)),
      },
      {
        'id': 2,
        'name': 'Black',
        'bank': 'Davivienda',
        'franchise': 'MASTERCARD',
        'creditLimit': 12000000,
        'monthlyRate': 1.9,
        'cutoffDay': 5,
        'paymentDueDay': 20,
        'currentBalance': 840000,
        'availableCredit': 11160000,
        'lastCutoffDate': _date(_ago(19)),
      },
      {
        'id': 3,
        'name': 'Gold',
        'bank': 'Banco de Bogotá',
        'franchise': 'AMEX',
        'creditLimit': 5000000,
        'monthlyRate': 2.3,
        'cutoffDay': 25,
        'paymentDueDay': 10,
        'currentBalance': 4100000,
        'availableCredit': 900000,
        'lastCutoffDate': _date(_ago(2)),
      },
    ];

List<Map<String, dynamic>> cardMovements() => <Map<String, dynamic>>[
      {
        'id': 1,
        'type': 'PURCHASE',
        'amount': 125500,
        'date': _date(_ago(1)),
        'cardBalanceAfter': 2350000,
        'description': 'Cena Restaurante',
      },
      {
        'id': 2,
        'type': 'INSTALLMENT_PURCHASE',
        'amount': 1800000,
        'date': _date(_ago(6)),
        'cardBalanceAfter': 2224500,
        'description': 'Portátil Lenovo (6 cuotas)',
        'installmentPlanId': 1,
      },
      {
        'id': 3,
        'type': 'PAYMENT',
        'amount': 500000,
        'date': _date(_ago(12)),
        'cardBalanceAfter': 424500,
        'description': 'Pago de tarjeta',
      },
      {
        'id': 4,
        'type': 'INTEREST',
        'amount': 38200,
        'date': _date(_ago(18)),
        'cardBalanceAfter': 924500,
        'description': 'Intereses del ciclo',
      },
      {
        'id': 5,
        'type': 'PURCHASE',
        'amount': 240000,
        'date': _date(_ago(22)),
        'cardBalanceAfter': 886300,
        'description': 'Supermercado',
      },
      {
        'id': 6,
        'type': 'FEE',
        'amount': 19900,
        'date': _date(_ago(28)),
        'cardBalanceAfter': 646300,
        'description': 'Cuota de manejo',
      },
    ];

List<Map<String, dynamic>> installments() => <Map<String, dynamic>>[
      for (int n = 1; n <= 6; n++)
        {
          'number': n,
          'capitalAmount': 300000,
          'interestAmount': 6 * 1000 - n * 800 + 18000,
          'dueDate': _date(DateTime(_today().year, _today().month + n - 1, 15)),
          'status': n <= 1 ? 'BILLED' : 'PENDING',
        },
    ];

// --- Servicios / suscripciones ---------------------------------------------

List<Map<String, dynamic>> recurring() => <Map<String, dynamic>>[
      _rec(1, 'Netflix', 15.99, 'MONTHLY', 3),
      _rec(2, 'Spotify', 9.99, 'MONTHLY', 6),
      _rec(3, 'Agua', 19.52, 'MONTHLY', 1),
      _rec(4, 'Gimnasio SmartFit', 89900, 'MONTHLY', 9),
      _rec(5, 'Internet hogar', 95000, 'MONTHLY', 14),
      _rec(6, 'Energía', 134500, 'MONTHLY', 20),
      _rec(7, 'Clases de natación', 45000, 'WEEKLY', 4, active: false),
    ];

Map<String, dynamic> _rec(int id, String name, num amount, String freq, int inDays,
        {bool active = true}) =>
    <String, dynamic>{
      'id': id,
      'name': name,
      'amount': amount,
      'frequency': freq,
      'nextPaymentDate': _date(_ahead(inDays)),
      'isActive': active,
    };

// --- Notificaciones ---------------------------------------------------------

List<Map<String, dynamic>> notifications() => <Map<String, dynamic>>[
      _notif(1, 'PAYMENT_REMINDER', 'Tarjeta Platinum vence en 2 días',
          'Tu pago mínimo es de \$145.000. Págalo a tiempo para evitar intereses.', false, 1),
      _notif(2, 'OVERSPEND_ALERT', 'Superaste tu presupuesto de Alimentación',
          'Llevas \$413.500 en Alimentación este mes, 18 % más que el mes pasado.', false, 5),
      _notif(3, 'MONTH_END_PREDICTION', 'Proyección de cierre de mes',
          'A este ritmo cerrarás el mes con gastos de \$9.400. Vas bien.', false, 26),
      _notif(4, 'WEEKLY_SUMMARY', 'Tu resumen semanal',
          'Esta semana gastaste \$470.390 y recibiste \$650.000.', true, 72),
      _notif(5, 'CARD_CYCLE_CLOSE', 'Cierre de ciclo de tu Visa',
          'Tu ciclo cerró hoy. Revisa el extracto antes de la fecha de pago.', true, 120),
      _notif(6, 'INACTIVITY_REMINDER', 'Te extrañamos',
          'Llevas 3 días sin registrar movimientos. ¿Registramos algo?', true, 200),
      _notif(7, 'SYSTEM', 'Bienvenido a KoroFin',
          'Activa el bloqueo biométrico en Ajustes para proteger tus finanzas.', true, 400),
    ];

Map<String, dynamic> _notif(
        int id, String type, String title, String message, bool read, int hoursAgo) =>
    <String, dynamic>{
      'id': id,
      'type': type,
      'title': title,
      'message': message,
      'read': read,
      'createdAt': _stamp(hoursAgo),
    };

const Map<String, dynamic> notificationPreferences = <String, dynamic>{
  'paymentReminders': true,
  'overspendAlerts': true,
  'weeklySummary': true,
  'inactivityReminders': false,
  'cardCycleClose': true,
  'emailEnabled': false,
};

// --- Asistente de IA --------------------------------------------------------

/// Más reciente primero (como responde el backend; el repositorio lo invierte).
List<Map<String, dynamic>> chatHistory() => <Map<String, dynamic>>[
      _msg(6, 'ASSISTANT',
          'Claro. Con \$248.500 de balance y un ahorro mensual de 34,5 %, podrías cubrir el pago mínimo de la Platinum (\$145.000) y aún dejar \$103.500 para imprevistos. ¿Quieres que te arme un plan de pagos?',
          2),
      _msg(5, 'USER', '¿Puedo pagar la tarjeta Platinum esta semana sin quedarme corto?', 3),
      _msg(4, 'ASSISTANT',
          'Tus mayores gastos fueron Renta (\$1.200.000), Supermercado (\$240.000) y Cena Restaurante (\$125.500). Alimentación y Renta suman 80 % de tu gasto del mes.',
          26),
      _msg(3, 'USER', '¿En qué gasté más este mes?', 27),
      _msg(2, 'ASSISTANT',
          '¡Hola, Jhon! Soy tu asistente financiero. Puedo analizar tus gastos, deudas y suscripciones. ¿Qué quieres revisar?',
          50),
      _msg(1, 'USER', 'Hola', 51),
    ];

Map<String, dynamic> _msg(int id, String role, String content, int hoursAgo) =>
    <String, dynamic>{
      'id': id,
      'role': role,
      'content': content,
      'providerName': role == 'ASSISTANT' ? 'Gemini' : null,
      'createdAt': _stamp(hoursAgo),
    };

const Map<String, dynamic> aiUsage = <String, dynamic>{
  'used': 12,
  'limit': 50,
  'remaining': 38,
};

const List<Map<String, dynamic>> aiProviders = <Map<String, dynamic>>[
  {'name': 'Gemini', 'configured': true, 'priority': 1},
  {'name': 'Groq', 'configured': true, 'priority': 2},
];

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:pwa_prueba/main.dart';
import 'package:pwa_prueba/theme.dart';

void main() {
  testWidgets('Uses Material 3 ThemeData with corporate colors and 3-min timeout', (
    WidgetTester tester,
  ) async {
    expect(kSessionInactivityTimeout, const Duration(minutes: 3));
    final theme = buildGestoPagoTheme();
    expect(theme.useMaterial3, isTrue);
    expect(theme.colorScheme.primary, kBrandNavy);
    expect(theme.colorScheme.secondary, kAccentBlue);
    expect(theme.colorScheme.tertiary, kGoldButton);
    expect(theme.scaffoldBackgroundColor, kBgSurface);
  });

  testWidgets('Dashboard closes session after 3 minutes of inactivity', (
    WidgetTester tester,
  ) async {
    String? expiredReason;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildGestoPagoTheme(),
        home: DashboardPage(
          api: ApiService('http://localhost:8080'),
          token: 'test-token',
          userEmail: 'cliente@test.com',
          loginData: const {},
          onLogout: () {},
          onSessionExpired: (reason) => expiredReason = reason,
        ),
      ),
    );

    expect(find.text('03:00'), findsOneWidget);
    await tester.pump(const Duration(minutes: 3));
    expect(expiredReason, isNotNull);
    expect(expiredReason!, contains('3 minutos'));
  });

  testWidgets('Shows login without a backend URL field', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const GestoPagoPwa());

    expect(find.text('Bienvenido'), findsOneWidget);
    expect(find.text('URL base del backend'), findsNothing);
    expect(find.text('Continuar'), findsOneWidget);
  });

  testWidgets('Opens registration from the login route', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const GestoPagoPwa());
    final openRegistration = find.text('Crear una cuenta nueva');
    await tester.ensureVisible(openRegistration);
    await tester.tap(openRegistration);
    await tester.pumpAndSettle();

    expect(find.text('Abre tu cuenta'), findsOneWidget);
    expect(find.text('CURP'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Crear cuenta'), findsOneWidget);
  });

  testWidgets('Registration blocks invalid chars, enforces limits, and turns password rules green', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const GestoPagoPwa());
    final openRegistration = find.text('Crear una cuenta nueva');
    await tester.ensureVisible(openRegistration);
    await tester.tap(openRegistration);
    await tester.pumpAndSettle();

    // Nombre(s): rechaza números
    final nombreField = find.widgetWithText(TextFormField, 'Nombre(s) *');
    await tester.ensureVisible(nombreField);
    await tester.enterText(nombreField, '677657Juan99');
    expect(tester.widget<TextFormField>(nombreField).controller!.text, 'Juan');

    // CURP: rechaza símbolos y limita a 18 caracteres
    final curpField = find.widgetWithText(TextFormField, 'CURP');
    await tester.ensureVisible(curpField);
    await tester.enterText(curpField, r'$%&/pelj950520hgtxr09extra');
    expect(tester.widget<TextFormField>(curpField).controller!.text, 'PELJ950520HGTXR09E');

    // Teléfono móvil: rechaza letras y limita a 10 dígitos
    final phoneField = find.widgetWithText(TextFormField, 'Teléfono móvil (10 dígitos para notificaciones) *');
    await tester.ensureVisible(phoneField);
    await tester.enterText(phoneField, 'werer432432123456');
    expect(tester.widget<TextFormField>(phoneField).controller!.text, '4324321234');

    // Catálogos País y Estado presentes + Nacionalidad ligada al país + doble nacionalidad
    expect(find.text('México'), findsOneWidget);
    expect(find.text('Mexicana'), findsOneWidget);
    expect(find.text('Estado / Entidad Federativa *'), findsOneWidget);
    final dualCheckbox = find.text('¿Tiene doble nacionalidad?');
    await tester.ensureVisible(dualCheckbox);
    await tester.tap(dualCheckbox);
    await tester.pump();
    expect(find.text('Segunda nacionalidad *'), findsOneWidget);

    // Ocupación: solo letras
    final ocupacionField = find.widgetWithText(TextFormField, 'Ocupación o Profesión *');
    await tester.ensureVisible(ocupacionField);
    await tester.enterText(ocupacionField, r'342%$&"Ingeniero');
    expect(tester.widget<TextFormField>(ocupacionField).controller!.text, 'Ingeniero');

    // Ingreso mensual: solo números y decimales
    final ingresoField = find.widgetWithText(TextFormField, r'Ingreso mensual estimado ($ MXN) *');
    await tester.ensureVisible(ingresoField);
    await tester.enterText(ingresoField, r'gfdfg$%#%$15000.50');
    expect(tester.widget<TextFormField>(ingresoField).controller!.text, '15000.50');

    // Checklist de contraseña: se vuelve verde al cumplirse
    final passField = find.widgetWithText(TextFormField, 'Contraseña de acceso *');
    await tester.ensureVisible(passField);
    await tester.enterText(passField, 'ClaveSegura1!');
    await tester.pump();
    final checkIcons = tester.widgetList<Icon>(find.byIcon(Icons.check_circle_rounded)).toList();
    expect(checkIcons.length, 5);
    for (final icon in checkIcons) {
      expect(icon.color, kSuccessFg);
    }
  });

  testWidgets('Unauthenticated navigation to protected routes redirects to login', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const GestoPagoPwa());
    final NavigatorState navigator = tester.state(find.byType(Navigator));
    navigator.pushNamed('/catalogo');
    await tester.pumpAndSettle();

    expect(find.text('Bienvenido'), findsOneWidget);
  });

  test('Unit tests for input formatters and country/nationality catalogs', () {
    final upper = UpperCaseTextFormatter().formatEditUpdate(
      TextEditingValue.empty,
      const TextEditingValue(text: 'pelj950520'),
    );
    expect(upper.text, 'PELJ950520');

    final decValid = DecimalInputFormatter().formatEditUpdate(
      TextEditingValue.empty,
      const TextEditingValue(text: r'abc$15000.50'),
    );
    expect(decValid.text, '15000.50');

    final decExtraDot = DecimalInputFormatter().formatEditUpdate(
      const TextEditingValue(text: '150.50'),
      const TextEditingValue(text: '150.50.'),
    );
    expect(decExtraDot.text, '150.50');

    expect(nacionalidadParaPais('México'), 'Mexicana');
    expect(nacionalidadParaPais('España'), 'Española');
    expect(estadosParaPais('México').length, 32);
  });

  testWidgets('Responsive layout on iPhone 17 Pro viewport (393x852) without overflow', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const GestoPagoPwa());
    expect(find.text('PuntoListo'), findsOneWidget);
    expect(find.byType(PuntoListoLogo), findsWidgets);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildGestoPagoTheme(),
        home: DashboardPage(
          api: ApiService('http://localhost:8080'),
          token: 'test-token',
          userEmail: 'cliente@puntolisto.com',
          loginData: const {},
          onLogout: () {},
          onSessionExpired: (_) {},
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.text('PuntoListo'), findsOneWidget);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:pwa_prueba/main.dart';
import 'package:pwa_prueba/registration_page.dart';
import 'package:pwa_prueba/theme.dart';

void main() {
  testWidgets(
    'Uses Material 3 ThemeData with corporate colors and 3-min timeout',
    (WidgetTester tester) async {
      expect(kSessionInactivityTimeout, const Duration(minutes: 3));
      final theme = buildGestoPagoTheme();
      expect(theme.useMaterial3, isTrue);
      expect(theme.colorScheme.primary, kBrandNavy);
      expect(theme.colorScheme.secondary, kAccentBlue);
      expect(theme.colorScheme.tertiary, kGoldButton);
      expect(theme.scaffoldBackgroundColor, kBgSurface);
    },
  );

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
    expect(find.text('CURP sugerida automáticamente *'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Continuar'), findsOneWidget);
  });

  testWidgets(
    'Registration validates fields while typing and blocks an incomplete step',
    (WidgetTester tester) async {
      await tester.pumpWidget(const GestoPagoPwa());
      final openRegistration = find.text('Crear una cuenta nueva');
      await tester.ensureVisible(openRegistration);
      await tester.tap(openRegistration);
      await tester.pumpAndSettle();

      // Nombre(s): rechaza números and surfaces the minimum length immediately.
      final nombreField = find.widgetWithText(TextFormField, 'Nombre(s) *');
      await tester.ensureVisible(nombreField);
      await tester.enterText(nombreField, '6J');
      await tester.pump();
      expect(tester.widget<TextFormField>(nombreField).controller!.text, 'J');
      expect(find.text('Debe tener entre 2 y 50 caracteres.'), findsNothing);

      final segundoNombreField = find.widgetWithText(
        TextFormField,
        'Segundo nombre (opcional)',
      );
      await tester.ensureVisible(segundoNombreField);
      await tester.tap(segundoNombreField);
      await tester.pump();
      expect(find.text('Debe tener entre 2 y 50 caracteres.'), findsOneWidget);
      expect(find.text('Este campo es obligatorio.'), findsNothing);

      final continueButton = find.widgetWithText(FilledButton, 'Continuar');
      await tester.ensureVisible(continueButton);
      await tester.tap(continueButton);
      await tester.pumpAndSettle();
      expect(find.text('Paso 1 de 5 · Identidad personal'), findsOneWidget);
      expect(find.text('Selecciona tu entidad de nacimiento.'), findsOneWidget);
    },
  );

  testWidgets(
    'Checks CURP and email availability and accepts long postal colonia lists',
    (WidgetTester tester) async {
      var isEmailAvailable = false;
      var isCurpAvailable = false;
      final queriedEmails = <String>[];
      final queriedCurps = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: buildGestoPagoTheme(),
          home: RegistrationPage(
            apiUrl: 'http://localhost:8080',
            register: (_) async => const {},
            checkCurpAvailability: (curp) async {
              queriedCurps.add(curp);
              return isCurpAvailable;
            },
            checkEmailAvailability: (email) async {
              queriedEmails.add(email);
              return isEmailAvailable;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nombre(s) *'),
        'Juan',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Apellido paterno *'),
        'Perez',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Apellido materno *'),
        'Lopez',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'RFC *'),
        'PELJ950520XXX',
      );

      final birthDate = find.textContaining('Seleccionar fecha de nacimiento');
      await tester.ensureVisible(birthDate);
      await tester.tap(birthDate);
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      var dropdowns = find.byType(DropdownButtonFormField<String>);
      tester
          .widget<DropdownButtonFormField<String>>(dropdowns.at(0))
          .onChanged
          ?.call('MASCULINO');
      tester
          .widget<DropdownButtonFormField<String>>(dropdowns.at(1))
          .onChanged
          ?.call('Guanajuato');
      tester
          .widget<DropdownButtonFormField<String>>(dropdowns.at(2))
          .onChanged
          ?.call('SOLTERO');
      await tester.pumpAndSettle();

      final curpField = find.widgetWithText(
        TextFormField,
        'CURP sugerida automáticamente *',
      );
      final rfcField = find.widgetWithText(TextFormField, 'RFC *');
      final curp = tester.widget<TextFormField>(curpField).controller!.text;
      final rfc = tester.widget<TextFormField>(rfcField).controller!.text;
      expect(curp, hasLength(18));
      expect(rfc, startsWith(curp.substring(0, 10)));
      expect(rfc.substring(10), 'XXX');

      final editedRfc = '${curp.substring(0, 10)}ABC';
      await tester.enterText(rfcField, editedRfc);
      expect(
        tester.widget<TextFormField>(rfcField).controller!.text,
        editedRfc,
      );

      final continueButton = find.widgetWithText(FilledButton, 'Continuar');
      await tester.ensureVisible(continueButton);
      await tester.tap(continueButton);
      await tester.pumpAndSettle();
      expect(
        find.text('Esta CURP ya está registrada. Verifica los datos.'),
        findsOneWidget,
      );
      expect(find.text('Paso 1 de 5 · Identidad personal'), findsOneWidget);
      expect(queriedCurps, [curp]);

      isCurpAvailable = true;
      await tester.ensureVisible(continueButton);
      await tester.tap(continueButton);
      await tester.pumpAndSettle();
      expect(find.text('Paso 2 de 5 · Contacto'), findsOneWidget);
      expect(queriedCurps, [curp, curp]);

      final emailField = find.widgetWithText(
        TextFormField,
        'Correo electrónico (Será tu usuario de acceso) *',
      );
      await tester.enterText(emailField, 'correo-invalido');
      await tester.pump();
      expect(find.text('Escribe un correo electrónico válido.'), findsNothing);

      await tester.ensureVisible(continueButton);
      await tester.tap(continueButton);
      await tester.pumpAndSettle();
      expect(
        find.text('Escribe un correo electrónico válido.'),
        findsOneWidget,
      );
      expect(find.text('Paso 2 de 5 · Contacto'), findsOneWidget);
      expect(queriedEmails, isEmpty);

      await tester.enterText(emailField, 'cliente@correo.com');
      final mobileField = find.widgetWithText(
        TextFormField,
        'Teléfono móvil (10 dígitos para notificaciones) *',
      );
      await tester.ensureVisible(mobileField);
      await tester.enterText(mobileField, '5512345678');
      await tester.ensureVisible(continueButton);
      await tester.tap(continueButton);
      await tester.pumpAndSettle();
      expect(
        find.text('Este correo ya está registrado. Usa otro correo.'),
        findsOneWidget,
      );
      expect(find.text('Paso 2 de 5 · Contacto'), findsOneWidget);
      expect(queriedEmails, ['cliente@correo.com']);

      isEmailAvailable = true;
      await tester.enterText(emailField, 'nuevo@correo.com');
      await tester.ensureVisible(continueButton);
      await tester.tap(continueButton);
      await tester.pumpAndSettle();
      expect(find.text('Paso 3 de 5 · Domicilio'), findsOneWidget);
      expect(queriedEmails, ['cliente@correo.com', 'nuevo@correo.com']);

      final coloniaField = find.widgetWithText(TextFormField, 'Colonia *');
      await tester.ensureVisible(coloniaField);
      await tester.enterText(coloniaField, 'C' * 625);
      await tester.pump();
      expect(
        tester.widget<TextFormField>(coloniaField).controller!.text.length,
        625,
      );
      await tester.enterText(coloniaField, 'C' * 2001);
      await tester.pump();
      expect(
        tester.widget<TextFormField>(coloniaField).controller!.text.length,
        2000,
      );
    },
  );

  testWidgets('Password checklist turns green when requirements are met', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PasswordRequirementsList(
            password: 'ClaveSegura1!',
            confirmation: 'ClaveSegura1!',
          ),
        ),
      ),
    );
    await tester.pump();
    final checkIcons = tester
        .widgetList<Icon>(find.byIcon(Icons.check_circle_rounded))
        .toList();
    expect(checkIcons.length, 6);
    for (final icon in checkIcons) {
      expect(icon.color, kSuccessFg);
    }
  });

  testWidgets(
    'Unauthenticated navigation to protected routes redirects to login',
    (WidgetTester tester) async {
      await tester.pumpWidget(const GestoPagoPwa());
      final NavigatorState navigator = tester.state(find.byType(Navigator));
      navigator.pushNamed('/catalogo');
      await tester.pumpAndSettle();

      expect(find.text('Bienvenido'), findsOneWidget);
    },
  );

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
    expect(nacionalidadParaPais('Japón'), 'Japón');
    expect(kOcupacionesCatalogo, contains('Ingeniero'));
    expect(kIngresosMensualesCatalogo, containsAll([1000, 10000, 50000]));
    expect(
      kIngresosMensualesCatalogo.toSet().length,
      kIngresosMensualesCatalogo.length,
    );
    expect(
      nacionalidadDesdeCurp(
        calcularCurp(
          nombres: 'Juan',
          segundoNombre: '',
          apellidoPaterno: 'Pérez',
          apellidoMaterno: 'López',
          fechaNacimiento: DateTime(1995, 5, 20),
          sexo: 'MASCULINO',
          entidadNacimiento: 'Nacido en el extranjero',
        ),
        paisDomicilio: 'Canadá',
      ),
      'Canadiense',
    );
    expect(
      nacionalidadDesdeCurp(
        calcularCurp(
          nombres: 'Juan',
          segundoNombre: '',
          apellidoPaterno: 'Pérez',
          apellidoMaterno: 'López',
          fechaNacimiento: DateTime(1995, 5, 20),
          sexo: 'MASCULINO',
          entidadNacimiento: 'Guanajuato',
        ),
        paisDomicilio: 'Canadá',
      ),
      'Mexicana',
    );
    final curpMexicana = calcularCurp(
      nombres: 'Juan',
      segundoNombre: '',
      apellidoPaterno: 'Pérez',
      apellidoMaterno: 'López',
      fechaNacimiento: DateTime(1995, 5, 20),
      sexo: 'MASCULINO',
      entidadNacimiento: 'Guanajuato',
    );
    expect(curpIndicaNacimientoMexico(curpMexicana), isTrue);
    expect(curpIndicaNacimientoMexico('CURP-inválida'), isFalse);
    expect(
      resolverMunicipioCodigoPostal('37810', localidad: 'Río Laja'),
      'Dolores Hidalgo',
    );
    expect(
      resolverMunicipioCodigoPostal(
        '37810',
        municipioReportado: 'Municipio API',
        localidad: 'Río Laja',
      ),
      'Dolores Hidalgo',
    );
    expect(
      resolverMunicipioCodigoPostal(
        '00000',
        municipioReportado: 'Municipio API',
        localidad: 'Localidad',
      ),
      'Municipio API',
    );
  });

  test('Generates CURP from personal details and rejects unsupported gender values', () {
    final curp = calcularCurp(
      nombres: 'Juan',
      segundoNombre: 'Carlos',
      apellidoPaterno: 'Pérez',
      apellidoMaterno: 'López',
      fechaNacimiento: DateTime(1995, 5, 20),
      sexo: 'MASCULINO',
      entidadNacimiento: 'Guanajuato',
    );
    expect(curp, isNotNull);
    expect(curp, matches(RegExp(r'^[A-Z]{4}\d{6}H[A-Z]{5}[A-Z0-9]\d$')));
    expect(
      calcularCurp(
        nombres: 'Juan',
        segundoNombre: '',
        apellidoPaterno: 'Pérez',
        apellidoMaterno: 'López',
        fechaNacimiento: DateTime(1995, 5, 20),
        sexo: 'OTRO',
        entidadNacimiento: 'Guanajuato',
      ),
      isNull,
    );
  });

  testWidgets(
    'Responsive layout on iPhone 17 Pro viewport (393x852) without overflow',
    (WidgetTester tester) async {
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
    },
  );
}

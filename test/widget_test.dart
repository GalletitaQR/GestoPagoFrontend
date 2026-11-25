import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:pwa_prueba/main.dart';

void main() {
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
}

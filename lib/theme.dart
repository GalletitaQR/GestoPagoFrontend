import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Paleta corporativa oficial de GestoPago
const Color kBrandNavy = Color(0xFF0B3C5D); // Color de marca / encabezado
const Color kBgSurface = Color(0xFFF4F7F9); // Fondo principal
const Color kTextDark = Color(0xFF1D2731); // Texto principal
const Color kAccentBlue = Color(0xFF328CC1); // Acento secundario
const Color kGoldButton = Color(0xFFD9B310); // Botón / ofertas

/// Tokens semánticos complementarios para interfaz Fintech Material 3
const Color kBorderSubtle = Color(0xFFDCE4EC);
const Color kTextMuted = Color(0xFF5D6D7E);
const Color kSurfaceSoft = Color(0xFFEAF3F9);
const Color kSuccessBg = Color(0xFFECFDF5);
const Color kSuccessFg = Color(0xFF047857);
const Color kWarningBg = Color(0xFFFFFBEB);
const Color kWarningFg = Color(0xFFB45309);
const Color kErrorBg = Color(0xFFFEF2F2);
const Color kErrorFg = Color(0xFFB42318);

/// Tema Material 3 inspirado en plataformas fintech y de pagos digitales
ThemeData buildGestoPagoTheme() {
  final baseScheme = ColorScheme.fromSeed(
    seedColor: kBrandNavy,
    brightness: Brightness.light,
  );

  final colorScheme = baseScheme.copyWith(
    primary: kBrandNavy,
    onPrimary: Colors.white,
    primaryContainer: kSurfaceSoft,
    onPrimaryContainer: kBrandNavy,
    secondary: kAccentBlue,
    onSecondary: Colors.white,
    secondaryContainer: const Color(0xFFDCEFF9),
    onSecondaryContainer: kBrandNavy,
    tertiary: kGoldButton,
    onTertiary: kTextDark,
    surface: Colors.white,
    surfaceContainerLowest: kBgSurface,
    surfaceContainerLow: const Color(0xFFF8FAFC),
    surfaceContainer: const Color(0xFFF1F5F9),
    onSurface: kTextDark,
    onSurfaceVariant: kTextMuted,
    outline: const Color(0xFFB8C6D4),
    outlineVariant: kBorderSubtle,
    error: kErrorFg,
    onError: Colors.white,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: kBgSurface,
    appBarTheme: const AppBarTheme(
      backgroundColor: kBrandNavy,
      foregroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 2,
      titleTextStyle: TextStyle(
        color: Colors.white,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: kBorderSubtle),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: kBrandNavy,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 15,
          letterSpacing: 0.1,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: kBrandNavy,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        side: const BorderSide(color: kBorderSubtle),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: kAccentBlue,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      labelStyle: const TextStyle(color: kTextMuted, fontSize: 14),
      hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: kBorderSubtle),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: kBorderSubtle),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: kAccentBlue, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: kErrorFg),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: kErrorFg, width: 2),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 3,
      indicatorColor: kSurfaceSoft,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? kBrandNavy : kTextMuted,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          color: selected ? kBrandNavy : kTextMuted,
          size: 24,
        );
      }),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: Colors.white,
      indicatorColor: kSurfaceSoft,
      selectedIconTheme: const IconThemeData(color: kBrandNavy, size: 24),
      unselectedIconTheme: const IconThemeData(color: kTextMuted, size: 22),
      selectedLabelTextStyle: const TextStyle(
        color: kBrandNavy,
        fontWeight: FontWeight.w700,
        fontSize: 13,
      ),
      unselectedLabelTextStyle: const TextStyle(
        color: kTextMuted,
        fontWeight: FontWeight.w500,
        fontSize: 13,
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: const Color(0xFFF1F5F9),
      selectedColor: kSurfaceSoft,
      side: const BorderSide(color: kBorderSubtle),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      labelStyle: const TextStyle(
        color: kTextDark,
        fontWeight: FontWeight.w600,
        fontSize: 12,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: const TextStyle(
        color: kBrandNavy,
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: kBrandNavy,
      contentTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dividerTheme: const DividerThemeData(
      color: kBorderSubtle,
      thickness: 1,
      space: 24,
    ),
    textTheme: const TextTheme(
      displaySmall: TextStyle(color: kBrandNavy, fontWeight: FontWeight.w800, letterSpacing: -0.5),
      headlineMedium: TextStyle(color: kBrandNavy, fontWeight: FontWeight.w800, letterSpacing: -0.4),
      headlineSmall: TextStyle(color: kBrandNavy, fontWeight: FontWeight.w700, letterSpacing: -0.2),
      titleLarge: TextStyle(color: kBrandNavy, fontWeight: FontWeight.w700, letterSpacing: -0.2),
      titleMedium: TextStyle(color: kTextDark, fontWeight: FontWeight.w600),
      bodyLarge: TextStyle(color: kTextDark, fontSize: 15),
      bodyMedium: TextStyle(color: kTextDark, fontSize: 14),
      bodySmall: TextStyle(color: kTextMuted, fontSize: 12),
    ),
  );
}

/// Catálogo oficial de países y sus entidades federativas / regiones
const List<String> kPaisesCatalogo = [
  'México',
  'Estados Unidos',
  'Canadá',
  'España',
  'Colombia',
  'Argentina',
  'Chile',
  'Perú',
];

const Map<String, String> kNacionalidadPorPais = {
  'México': 'Mexicana',
  'Estados Unidos': 'Estadounidense',
  'Canadá': 'Canadiense',
  'España': 'Española',
  'Colombia': 'Colombiana',
  'Argentina': 'Argentina',
  'Chile': 'Chilena',
  'Perú': 'Peruana',
};

const List<String> kNacionalidadesCatalogo = [
  'Mexicana',
  'Estadounidense',
  'Canadiense',
  'Española',
  'Colombiana',
  'Argentina',
  'Chilena',
  'Peruana',
  'Brasileña',
  'Francesa',
  'Alemana',
  'Italiana',
  'Británica',
  'Japonesa',
];

String nacionalidadParaPais(String? pais) =>
    kNacionalidadPorPais[pais] ?? pais ?? 'Mexicana';

const Map<String, List<String>> kEstadosPorPais = {
  'México': [
    'Aguascalientes',
    'Baja California',
    'Baja California Sur',
    'Campeche',
    'Chiapas',
    'Chihuahua',
    'Ciudad de México',
    'Coahuila',
    'Colima',
    'Durango',
    'Estado de México',
    'Guanajuato',
    'Guerrero',
    'Hidalgo',
    'Jalisco',
    'Michoacán',
    'Morelos',
    'Nayarit',
    'Nuevo León',
    'Oaxaca',
    'Puebla',
    'Querétaro',
    'Quintana Roo',
    'San Luis Potosí',
    'Sinaloa',
    'Sonora',
    'Tabasco',
    'Tamaulipas',
    'Tlaxcala',
    'Veracruz',
    'Yucatán',
    'Zacatecas',
  ],
  'Estados Unidos': [
    'Arizona',
    'California',
    'Colorado',
    'Florida',
    'Georgia',
    'Illinois',
    'Nevada',
    'New Mexico',
    'New York',
    'Texas',
    'Washington',
    'Otra entidad',
  ],
  'Canadá': [
    'Alberta',
    'British Columbia',
    'Manitoba',
    'Ontario',
    'Quebec',
    'Otra provincia',
  ],
  'España': [
    'Andalucía',
    'Aragón',
    'Cataluña',
    'Comunidad de Madrid',
    'Comunidad Valenciana',
    'Galicia',
    'País Vasco',
    'Otra comunidad',
  ],
  'Colombia': [
    'Antioquia',
    'Atlántico',
    'Bogotá D.C.',
    'Bolívar',
    'Cundinamarca',
    'Valle del Cauca',
    'Otro departamento',
  ],
  'Argentina': [
    'Buenos Aires',
    'Ciudad Autónoma de Buenos Aires',
    'Córdoba',
    'Mendoza',
    'Santa Fe',
    'Otra provincia',
  ],
  'Chile': [
    'Antofagasta',
    'Biobío',
    'Región Metropolitana',
    'Valparaíso',
    'Otra región',
  ],
  'Perú': [
    'Arequipa',
    'Cusco',
    'La Libertad',
    'Lima',
    'Piura',
    'Otro departamento',
  ],
};

List<String> estadosParaPais(String? pais, {String? currentEstado}) {
  final list = List<String>.from(
    kEstadosPorPais[pais] ?? const ['Otra entidad'],
  );
  if (currentEstado != null &&
      currentEstado.isNotEmpty &&
      !list.contains(currentEstado)) {
    list.insert(0, currentEstado);
  }
  return list;
}

/// Convierte automáticamente a mayúsculas al escribir (CURP / RFC)
class UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    return newValue.copyWith(text: newValue.text.toUpperCase());
  }
}

/// Permite únicamente dígitos numéricos y máximo un punto decimal con 2 decimales
class DecimalInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final cleaned = newValue.text.replaceAll(RegExp(r'[^0-9.]'), '');
    final parts = cleaned.split('.');
    if (parts.length > 2) {
      return oldValue;
    }
    if (parts.length == 2 && parts[1].length > 2) {
      return oldValue;
    }
    return TextEditingValue(
      text: cleaned,
      selection: TextSelection.collapsed(offset: cleaned.length),
    );
  }
}

/// Lista interactiva de requisitos de contraseña que cambian a verde al cumplirse
class PasswordRequirementsList extends StatelessWidget {
  const PasswordRequirementsList({
    required this.password,
    this.confirmation,
    super.key,
  });

  final String password;
  final String? confirmation;

  static final RegExp _specialRegex = RegExp(
    r'[@$!%*?&!#%&\x27()*+,\-./:;<=>?@\[\]^_`{|}~]',
  );

  @override
  Widget build(BuildContext context) {
    final hasLength = password.length >= 8 && password.length <= 64;
    final hasUpper = RegExp(r'[A-Z]').hasMatch(password);
    final hasLower = RegExp(r'[a-z]').hasMatch(password);
    final hasDigit = RegExp(r'\d').hasMatch(password);
    final hasSpecial = _specialRegex.hasMatch(password);
    final matchesConfirm =
        confirmation != null && password.isNotEmpty && password == confirmation;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kBorderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Requisitos de contraseña segura',
            style: TextStyle(
              color: kBrandNavy,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          _RequirementRow(
            label: 'Entre 8 y 64 caracteres',
            met: hasLength,
          ),
          _RequirementRow(
            label: 'Al menos una letra mayúscula (A-Z)',
            met: hasUpper,
          ),
          _RequirementRow(
            label: 'Al menos una letra minúscula (a-z)',
            met: hasLower,
          ),
          _RequirementRow(
            label: 'Al menos un número (0-9)',
            met: hasDigit,
          ),
          _RequirementRow(
            label: 'Al menos un carácter especial (@, \$, !, %, *, #, etc.)',
            met: hasSpecial,
          ),
          if (confirmation != null)
            _RequirementRow(
              label: 'Las contraseñas coinciden',
              met: matchesConfirm,
            ),
        ],
      ),
    );
  }
}

class _RequirementRow extends StatelessWidget {
  const _RequirementRow({required this.label, required this.met});

  final String label;
  final bool met;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(
            met ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
            size: 16,
            color: met ? kSuccessFg : const Color(0xFF94A3B8),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: met ? FontWeight.w600 : FontWeight.w400,
                color: met ? kSuccessFg : kTextMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Logotipo oficial de PuntoListo con respaldo visual seguro
class PuntoListoLogo extends StatelessWidget {
  const PuntoListoLogo({this.size = 40, this.borderRadius = 10, super.key});

  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Container(
        width: size,
        height: size,
        color: Colors.white,
        child: Image.asset(
          'assets/images/puntolisto_logo.jpg',
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Container(
            color: kGoldButton,
            alignment: Alignment.center,
            child: Icon(Icons.check_circle_rounded, color: kBrandNavy, size: size * 0.6),
          ),
        ),
      ),
    );
  }
}

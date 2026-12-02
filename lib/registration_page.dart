import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'theme.dart';

class RegistrationPage extends StatefulWidget {
  const RegistrationPage({
    required this.apiUrl,
    required this.register,
    required this.checkCurpAvailability,
    required this.checkEmailAvailability,
    super.key,
  });

  final String apiUrl;
  final Future<Map<String, dynamic>> Function(Map<String, dynamic>) register;
  final Future<bool> Function(String) checkCurpAvailability;
  final Future<bool> Function(String) checkEmailAvailability;

  @override
  State<RegistrationPage> createState() => _RegistrationPageState();
}

class _RegistrationPageState extends State<RegistrationPage> {
  final _formKey = GlobalKey<FormState>();
  final Map<String, TextEditingController> _fields = {
    for (final name in _fieldNames) name: TextEditingController(),
  };
  final Map<String, FocusNode> _fieldFocusNodes = {
    for (final name in _fieldNames) name: FocusNode(),
  };
  final Set<String> _focusedFields = {};
  final Set<String> _blurredFields = {};
  final List<_CountryOption> _countryOptions = [
    const _CountryOption('MX', 'México'),
    const _CountryOption('US', 'Estados Unidos'),
    const _CountryOption('CA', 'Canadá'),
    const _CountryOption('ES', 'España'),
    const _CountryOption('CO', 'Colombia'),
    const _CountryOption('AR', 'Argentina'),
    const _CountryOption('CL', 'Chile'),
    const _CountryOption('PE', 'Perú'),
  ];
  String? _sex;
  String? _maritalStatus;
  String _country = 'México';
  String _countryCode = 'MX';
  String? _birthState;
  bool _hasDualNationality = false;
  String? _secondNationality;
  DateTime? _birthDate;
  bool _acceptedPrivacy = false;
  bool _loading = false;
  bool _checkingAvailability = false;
  String? _error;
  String? _curpAvailabilityError;
  String? _emailAvailabilityError;
  bool _showPassword = false;
  bool _showPasswordConfirmation = false;
  bool _countriesLoading = true;
  String? _countriesError;
  Timer? _postalLookupTimer;
  bool _postalLookupLoading = false;
  bool _postalFieldsLocked = false;
  String? _postalLookupMessage;
  int _currentStep = 0;

  bool get _curpRequiresMexico =>
      curpIndicaNacimientoMexico(_fields['curp']!.text);

  static const _fieldNames = [
    'nombre',
    'segundoNombre',
    'apellidoPaterno',
    'apellidoMaterno',
    'curp',
    'rfc',
    'correo',
    'telefonoMovil',
    'telefonoAlternativo',
    'ocupacion',
    'empresa',
    'ingresoMensual',
    'calle',
    'numeroExterior',
    'numeroInterior',
    'colonia',
    'municipio',
    'estado',
    'codigoPostal',
    'password',
    'passwordConfirmacion',
  ];

  static const Color primaryNavy = kBrandNavy;
  static const Color textDark = kTextDark;
  static const Color accentBlue = kAccentBlue;
  static const Color goldAccent = kGoldButton;
  static const Color bgSurface = kBgSurface;

  String get _computedNationality {
    final primary = nacionalidadDesdeCurp(
      _fields['curp']!.text,
      paisDomicilio: _country,
    );
    if (_hasDualNationality &&
        _secondNationality != null &&
        _secondNationality!.isNotEmpty &&
        _secondNationality != primary) {
      return '$primary y $_secondNationality';
    }
    return primary;
  }

  @override
  void initState() {
    super.initState();
    for (final entry in _fieldFocusNodes.entries) {
      entry.value.addListener(() {
        if (entry.value.hasFocus) {
          _focusedFields.add(entry.key);
        } else if (_focusedFields.remove(entry.key) && mounted) {
          setState(() => _blurredFields.add(entry.key));
        }
      });
    }
    _loadCountries();
  }

  @override
  void dispose() {
    _postalLookupTimer?.cancel();
    for (final controller in _fields.values) {
      controller.dispose();
    }
    for (final focusNode in _fieldFocusNodes.values) {
      focusNode.dispose();
    }
    super.dispose();
  }

  String _value(String key) => _fields[key]!.text.trim();

  String? _validateField(String? rawValue, String key) {
    final value = rawValue?.trim() ?? '';
    if (key == 'segundoNombre' ||
        key == 'telefonoAlternativo' ||
        key == 'numeroInterior') {
      if (value.isEmpty) return null;
    } else if (value.isEmpty) {
      return 'Este campo es obligatorio.';
    }

    switch (key) {
      case 'nombre':
      case 'segundoNombre':
      case 'apellidoPaterno':
      case 'apellidoMaterno':
        if (key == 'segundoNombre' && value.isEmpty) return null;
        if (value.length < 2 || value.length > 50) {
          return 'Debe tener entre 2 y 50 caracteres.';
        }
        if (!RegExp(r'^[a-zA-ZáéíóúÁÉÍÓÚñÑüÜ\s]+$').hasMatch(value)) {
          return 'Solo se permiten letras y espacios, sin números ni símbolos.';
        }
        break;

      case 'curp':
        final upper = value.toUpperCase();
        if (upper.isEmpty) {
          return _sex == 'OTRO'
              ? 'Captura la CURP oficial para este caso.'
              : 'Completa los datos personales para calcular la CURP.';
        }
        if (upper.length != 18) {
          return 'La CURP debe tener exactamente 18 caracteres.';
        }
        if (!RegExp(r'^[A-Z]{4}\d{6}[HM][A-Z]{5}[A-Z0-9]\d$').hasMatch(upper)) {
          return 'CURP inválida; solo alfanuméricos sin símbolos (ej. AAAA000000HAAAAAA0).';
        }
        if (_curpAvailabilityError != null) {
          return _curpAvailabilityError;
        }
        break;

      case 'rfc':
        final upper = value.toUpperCase();
        if (upper.length < 12 || upper.length > 13) {
          return 'El RFC debe contener 12 o 13 caracteres.';
        }
        if (!RegExp(r'^[A-ZÑ]{3,4}\d{6}[A-Z0-9]{3}$').hasMatch(upper)) {
          return 'RFC inválido; sin símbolos especiales (ej. AAAA000000XXX).';
        }
        break;

      case 'correo':
        if (value.length > 100) {
          return 'El correo no puede exceder 100 caracteres.';
        }
        if (!RegExp(r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$')
            .hasMatch(value)) {
          return 'Escribe un correo electrónico válido.';
        }
        if (_emailAvailabilityError != null) {
          return _emailAvailabilityError;
        }
        break;

      case 'telefonoMovil':
        if (!RegExp(r'^\d{10}$').hasMatch(value)) {
          return 'El teléfono móvil debe tener exactamente 10 dígitos numéricos.';
        }
        break;

      case 'telefonoAlternativo':
        if (value.isNotEmpty && !RegExp(r'^\d{7,15}$').hasMatch(value)) {
          return 'El teléfono alternativo debe tener entre 7 y 15 dígitos numéricos.';
        }
        break;

      case 'codigoPostal':
        if (_countryCode == 'MX' && !RegExp(r'^\d{5}$').hasMatch(value)) {
          return 'El código postal de México debe contener exactamente 5 dígitos.';
        }
        if (_countryCode != 'MX' &&
            !RegExp(r'^[A-Za-z0-9][A-Za-z0-9 -]{1,11}$').hasMatch(value)) {
          return 'Escribe un código postal válido (2 a 12 letras, números o guiones).';
        }
        break;

      case 'ocupacion':
        if (value.length < 2 || value.length > 100) {
          return 'Debe tener entre 2 y 100 caracteres.';
        }
        if (!RegExp(r'^[a-zA-ZáéíóúÁÉÍÓÚñÑüÜ\s]+$').hasMatch(value)) {
          return 'La ocupación solo permite letras y espacios, sin números ni símbolos.';
        }
        break;

      case 'empresa':
        if (value.length < 2 || value.length > 100) {
          return 'Debe tener entre 2 y 100 caracteres.';
        }
        if (!RegExp(r'^[a-zA-Z0-9áéíóúÁÉÍÓÚñÑüÜ\s.,-]+$').hasMatch(value)) {
          return 'La empresa contiene símbolos especiales no permitidos.';
        }
        break;

      case 'ingresoMensual':
        final amount = double.tryParse(value);
        if (amount == null ||
            !amount.isFinite ||
            amount <= 0 ||
            amount > 99999999.99) {
          return 'Escribe un ingreso numérico válido entre \$0.01 y \$99,999,999.99.';
        }
        break;

      case 'password':
        if (value.length < 8 || value.length > 64) {
          return 'Debe tener entre 8 y 64 caracteres.';
        }
        if (!RegExp(r'(?=.*[A-Z])').hasMatch(value)) {
          return 'Debe incluir al menos una letra mayúscula.';
        }
        if (!RegExp(r'(?=.*[a-z])').hasMatch(value)) {
          return 'Debe incluir al menos una letra minúscula.';
        }
        if (!RegExp(r'(?=.*\d)').hasMatch(value)) {
          return 'Debe incluir al menos un número.';
        }
        if (!RegExp(r'(?=.*[@$!%*?&!#%&\x27()*+,\-./:;<=>?@\[\]^_`{|}~])')
            .hasMatch(value)) {
          return 'Debe incluir al menos un carácter especial (@, \$, !, %, *, #, etc.).';
        }
        break;

      case 'passwordConfirmacion':
        if (value != _value('password')) {
          return 'Las contraseñas no coinciden.';
        }
        break;

      case 'calle':
        if (value.length < 2 || value.length > 100) {
          return 'La calle debe tener entre 2 y 100 caracteres.';
        }
        if (!RegExp(r'^[a-zA-Z0-9áéíóúÁÉÍÓÚñÑüÜ\s.,#-]+$').hasMatch(value)) {
          return 'La calle contiene caracteres no permitidos.';
        }
        break;

      case 'numeroExterior':
      case 'numeroInterior':
        if (value.length > 20) {
          return 'No puede exceder 20 caracteres.';
        }
        if (!RegExp(r'^[a-zA-Z0-9\s/-]+$').hasMatch(value)) {
          return 'Solo acepta letras, números, guion o diagonal.';
        }
        break;

      case 'colonia':
        if (value.length < 2 || value.length > 2000) {
          return 'La colonia debe tener entre 2 y 2000 caracteres.';
        }
        if (!_localityPattern.hasMatch(value)) {
          return 'La colonia contiene caracteres no permitidos.';
        }
        break;

      case 'municipio':
      case 'estado':
        if (value.length < 2 || value.length > 100) {
          return 'Debe tener entre 2 y 100 caracteres.';
        }
        if (!_localityPattern.hasMatch(value)) {
          return 'Solo se permiten letras, espacios, puntos y guiones.';
        }
        break;
    }
    return null;
  }

  int _maxLengthFor(String key) => switch (key) {
    'nombre' ||
    'segundoNombre' ||
    'apellidoPaterno' ||
    'apellidoMaterno' ||
    'nacionalidad' => 50,
    'curp' => 18,
    'rfc' => 13,
    'correo' => 100,
    'telefonoMovil' => 10,
    'telefonoAlternativo' => 15,
    'codigoPostal' => 12,
    'numeroExterior' || 'numeroInterior' => 20,
    'ingresoMensual' => 11,
    'password' || 'passwordConfirmacion' => 64,
    'colonia' => 2000,
    'calle' || 'municipio' || 'estado' || 'ocupacion' || 'empresa' => 100,
    _ => 100,
  };

  List<TextInputFormatter> _inputFormattersFor(String key) {
    final limit = LengthLimitingTextInputFormatter(_maxLengthFor(key));
    return switch (key) {
      'nombre' ||
      'segundoNombre' ||
      'apellidoPaterno' ||
      'apellidoMaterno' ||
      'nacionalidad' ||
      'ocupacion' => [
        FilteringTextInputFormatter.allow(RegExp(r'[a-zA-ZáéíóúÁÉÍÓÚñÑüÜ\s]')),
        limit,
      ],
      'curp' => [
        FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9]')),
        UpperCaseTextFormatter(),
        limit,
      ],
      'rfc' => [
        FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9ñÑ]')),
        UpperCaseTextFormatter(),
        limit,
      ],
      'telefonoMovil' ||
      'telefonoAlternativo' => [FilteringTextInputFormatter.digitsOnly, limit],
      'codigoPostal' when _countryCode == 'MX' => [
        FilteringTextInputFormatter.digitsOnly,
        limit,
      ],
      'codigoPostal' => [
        FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9 -]')),
        limit,
      ],
      'ingresoMensual' => [DecimalInputFormatter(), limit],
      'correo' => [FilteringTextInputFormatter.deny(RegExp(r'\s')), limit],
      'municipio' || 'estado' || 'colonia' => [
        FilteringTextInputFormatter.allow(
          RegExp(r"[\p{L}\p{M}0-9\s.,'’()\-]", unicode: true),
        ),
        limit,
      ],
      'numeroExterior' || 'numeroInterior' => [
        FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9\s/-]')),
        limit,
      ],
      'calle' => [
        FilteringTextInputFormatter.allow(
          RegExp(r'[a-zA-Z0-9áéíóúÁÉÍÓÚñÑüÜ\s.,#-]'),
        ),
        limit,
      ],
      'empresa' => [
        FilteringTextInputFormatter.allow(
          RegExp(r'[a-zA-Z0-9áéíóúÁÉÍÓÚñÑüÜ\s.,-]'),
        ),
        limit,
      ],
      _ => [limit],
    };
  }

  Future<void> _loadCountries() async {
    if (mounted && !_countriesLoading) {
      setState(() {
        _countriesLoading = true;
        _countriesError = null;
      });
    }
    try {
      final bundledPayload = jsonDecode(
        await rootBundle.loadString('assets/data/countries_iso.json'),
      );
      final bundledCountries = _parseCountryOptions(bundledPayload);
      if (bundledCountries.isEmpty ||
          !bundledCountries.any((country) => country.code == 'MX')) {
        throw const FormatException(
          'El catálogo local no contiene países válidos.',
        );
      }
      if (!mounted) return;
      setState(() {
        _countryOptions
          ..clear()
          ..addAll(bundledCountries);
        _countriesLoading = false;
        _countriesError = null;
      });

      final response = await http
          .get(
            Uri.parse('https://countriesnow.space/api/v0.1/countries/iso'),
            headers: const {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) {
        throw Exception(
          'El catálogo de países respondió ${response.statusCode}.',
        );
      }
      final payload = jsonDecode(response.body) as Map<String, dynamic>;
      final data = payload['data'];
      if (payload['error'] == true || data is! List || data.isEmpty) {
        throw const FormatException(
          'La respuesta del catálogo de países no es válida.',
        );
      }
      final countries = _parseCountryOptions(data);
      if (countries.isEmpty ||
          !countries.any((country) => country.code == 'MX')) {
        throw const FormatException('El catálogo no contiene países válidos.');
      }
      countries.sort((a, b) => a.name.compareTo(b.name));
      if (!mounted) return;
      setState(() {
        _countryOptions
          ..clear()
          ..addAll(countries);
        _countriesLoading = false;
        _countriesError = null;
      });
    } on Exception catch (exception) {
      if (!mounted) return;
      setState(() {
        _countriesLoading = false;
        _countriesError =
            'No fue posible actualizar el catálogo de países. Se conserva el catálogo local. ${exception.toString().replaceAll('Exception: ', '')}';
      });
    }
  }

  List<_CountryOption> _parseCountryOptions(Object? data) {
    if (data is! List) return [];
    const localizedNames = {
      'MX': 'México',
      'US': 'Estados Unidos',
      'CA': 'Canadá',
      'ES': 'España',
      'CO': 'Colombia',
      'AR': 'Argentina',
      'CL': 'Chile',
      'PE': 'Perú',
      'GB': 'Reino Unido',
      'DE': 'Alemania',
      'JP': 'Japón',
      'BR': 'Brasil',
    };
    final countries = <_CountryOption>[];
    for (final entry in data) {
      if (entry is! Map) continue;
      final code = (entry['Iso2'] ?? entry['iso2'] ?? entry['code'])
          ?.toString()
          .toUpperCase();
      final apiName = entry['name']?.toString().trim();
      if (code == null ||
          !RegExp(r'^[A-Z]{2}$').hasMatch(code) ||
          apiName == null ||
          apiName.isEmpty) {
        continue;
      }
      countries.add(_CountryOption(code, localizedNames[code] ?? apiName));
    }
    countries.sort((a, b) => a.name.compareTo(b.name));
    return countries;
  }

  void _schedulePostalLookup(String postalCode) {
    _postalLookupTimer?.cancel();
    if (_postalFieldsLocked) {
      _fields['estado']!.clear();
      _fields['municipio']!.clear();
      _fields['colonia']!.clear();
      _postalFieldsLocked = false;
      _blurredFields.removeAll({'estado', 'municipio', 'colonia'});
    }
    _postalLookupMessage = null;
    final normalized = postalCode.trim();
    final validForLookup = _countryCode == 'MX'
        ? RegExp(r'^\d{5}$').hasMatch(normalized)
        : RegExp(r'^[A-Za-z0-9][A-Za-z0-9 -]{1,11}$').hasMatch(normalized);
    if (!validForLookup) {
      if (mounted) setState(() {});
      return;
    }
    _postalLookupTimer = Timer(
      const Duration(milliseconds: 450),
      () => _lookupPostalCode(normalized, _countryCode),
    );
    setState(() => _postalLookupLoading = false);
  }

  Future<void> _lookupPostalCode(String postalCode, String countryCode) async {
    setState(() {
      _postalLookupLoading = true;
      _postalLookupMessage = null;
    });
    try {
      final response = await http
          .get(
            Uri.https(
              'api.zippopotam.us',
              '/${countryCode.toLowerCase()}/${Uri.encodeComponent(postalCode)}',
            ),
          )
          .timeout(const Duration(seconds: 10));
      if (postalCode != _fields['codigoPostal']!.text.trim() ||
          countryCode != _countryCode ||
          !mounted) {
        return;
      }
      if (response.statusCode == 404) {
        setState(() {
          _postalLookupMessage = 'No se encontró este código postal. Captura el domicilio manualmente.';
        });
        return;
      }
      if (response.statusCode != 200) {
        throw Exception('La consulta postal respondió ${response.statusCode}.');
      }
      final payload = jsonDecode(response.body) as Map<String, dynamic>;
      final places = payload['places'];
      if (places is! List || places.isEmpty || places.first is! Map) {
        throw const FormatException(
          'La respuesta postal no contiene localidades.',
        );
      }
      final postalPlaces = places.whereType<Map>().toList();
      final place = postalPlaces.first;
      final localities = postalPlaces
          .map(
            (place) =>
                (place['place name'] ??
                        place['locality'] ??
                        place['city'] ??
                        place['municipality'])
                    ?.toString()
                    .trim() ??
                '',
          )
          .where((locality) => locality.isNotEmpty)
          .toSet()
          .toList();
      final locality = localities.firstOrNull ?? '';
      final state = place['state']?.toString().trim() ?? '';
      if (locality.isEmpty || state.isEmpty) {
        throw const FormatException(
          'La respuesta postal no contiene estado y localidad.',
        );
      }
      final reportedMunicipality =
          (place['municipality'] ?? place['county'] ?? place['city'])
              ?.toString()
              .trim();
      final municipality = resolverMunicipioCodigoPostal(
        postalCode,
        municipioReportado: reportedMunicipality,
        localidad: locality,
      );
      final neighborhood = localities.join(', ');
      _fields['estado']!.text = state;
      _fields['municipio']!.text = municipality;
      _fields['colonia']!.text = neighborhood;
      setState(() {
        _postalFieldsLocked = true;
        _postalLookupMessage = 'Estado, municipio y colonia consultados y bloqueados para edición.';
      });
    } on Exception catch (exception) {
      if (!mounted ||
          postalCode != _fields['codigoPostal']!.text.trim() ||
          countryCode != _countryCode) {
        return;
      }
      setState(() {
        _postalLookupMessage =
            'No se pudo consultar el código postal. Captura el domicilio manualmente. ${exception.toString().replaceAll('Exception: ', '')}';
      });
    } finally {
      if (mounted &&
          postalCode == _fields['codigoPostal']!.text.trim() &&
          countryCode == _countryCode) {
        setState(() => _postalLookupLoading = false);
      }
    }
  }

  void _onCountryChanged(_CountryOption? country) {
    if (country == null) return;
    if (_curpRequiresMexico && country.code != 'MX') return;
    setState(() {
      _applyCountry(country);
      if (_secondNationality ==
          nacionalidadDesdeCurp(
            _fields['curp']!.text,
            paisDomicilio: country.name,
          )) {
        _secondNationality = null;
      }
    });
    _postalLookupTimer?.cancel();
  }

  void _applyCountry(_CountryOption country) {
    _countryCode = country.code;
    _country = country.name;
    _fields['estado']!.clear();
    _fields['municipio']!.clear();
    _fields['colonia']!.clear();
    _fields['codigoPostal']!.clear();
    _postalFieldsLocked = false;
    _blurredFields.removeAll({
      'estado',
      'municipio',
      'colonia',
      'codigoPostal',
    });
    _postalLookupMessage = null;
    _postalLookupLoading = false;
    _postalLookupTimer?.cancel();
  }

  void _refreshCurp() {
    final curp = calcularCurp(
      nombres: _fields['nombre']!.text,
      segundoNombre: _fields['segundoNombre']!.text,
      apellidoPaterno: _fields['apellidoPaterno']!.text,
      apellidoMaterno: _fields['apellidoMaterno']!.text,
      fechaNacimiento: _birthDate,
      sexo: _sex,
      entidadNacimiento: _birthState,
    );
    _fields['curp']!.text = curp ?? '';
    _syncRfcPrefixFromCurp(curp);
    if (_curpRequiresMexico && _countryCode != 'MX') {
      final mexico = _countryOptions.firstWhere(
        (country) => country.code == 'MX',
        orElse: () => const _CountryOption('MX', 'México'),
      );
      _applyCountry(mexico);
    }
    if (_hasDualNationality &&
        _secondNationality == 'Mexicana' &&
        curp != null &&
        curp.substring(11, 13) != 'NE') {
      _secondNationality = null;
    }
    setState(() {});
  }

  void _syncRfcPrefixFromCurp(String? curp) {
    final normalizedCurp = curp?.trim().toUpperCase() ?? '';
    if (normalizedCurp.length < 10) return;

    final currentRfc = _fields['rfc']!.text;
    final homoclave = currentRfc.length > 10 ? currentRfc.substring(10) : '';
    _fields['rfc']!.text = '${normalizedCurp.substring(0, 10)}$homoclave';
  }

  Future<void> _selectBirthDate() async {
    final today = DateTime.now();
    final latestAllowedDate = DateTime(today.year - 18, today.month, today.day);
    final date = await showDatePicker(
      context: context,
      initialDate:
          _birthDate ?? DateTime(today.year - 25, today.month, today.day),
      firstDate: DateTime(today.year - 120, today.month, today.day),
      lastDate: latestAllowedDate,
      helpText: 'Selecciona tu fecha de nacimiento (Mayor de 18 años)',
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: primaryNavy,
              onPrimary: Colors.white,
              onSurface: textDark,
            ),
          ),
          child: child!,
        );
      },
    );
    if (date != null) {
      setState(() {
        _birthDate = date;
        _error = null;
      });
      _refreshCurp();
    }
  }

  void _showTermsAndConditions() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: const [
            Icon(Icons.gavel_rounded, color: primaryNavy),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Términos, Condiciones y Aviso de Privacidad',
                style: TextStyle(
                  color: primaryNavy,
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 580,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text(
                  'CONTRATO DE ADHESIÓN DE CUENTA DIGITAL Y COMERCIO ELECTRÓNICO',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: primaryNavy,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'El presente instrumento regula la apertura, administración y uso de la Cuenta Digital asociada a la plataforma de Servicios Bancarios y Comercio Digital GestoPago, conforme al marco legal de la Ley Federal de Protección de Datos Personales en Posesión de los Particulares (LFPDPPP) y las directrices aplicables de CONDUSEF y CNBV.\n\n'
                  '1. APERTURA Y ASIGNACIÓN DE CUENTA BANCARIA:\n'
                  'Al completar el registro, el sistema genera de forma automática e inmediata una cuenta bancaria única (prefijo 7420) ligada al usuario registrado. El número de cuenta es gestionado por la infraestructura bancaria y se asocia a su identidad digital.\n\n'
                  '2. PROTECCIÓN Y TRATAMIENTO DE DATOS PERSONALES:\n'
                  'La información recabada (Nombre, CURP, RFC, Domicilio, Contacto y Datos Laborales) es utilizada exclusivamente para verificar identidad, prevenir operaciones con recursos de procedencia ilícita y gestionar transacciones financieras. No se comercializan ni transfieren datos a terceros no autorizados.\n\n'
                  '3. AUTENTICACIÓN ROBUSTA Y DOBLE FACTOR (2FA):\n'
                  'El acceso al ecosistema requiere autenticación primaria mediante contraseña robusta (cifrada con algoritmo BCrypt) y autenticación secundaria mediante contraseñas temporales de un solo uso (TOTP) compatibles con Google Authenticator. El cliente es responsable de custodiar sus credenciales.\n\n'
                  '4. CONTROL DE SESIÓN ACTIVA ÚNICA:\n'
                  'Por estándares estrictos de ciberseguridad, el usuario únicamente puede mantener una sesión activa simultánea entre la plataforma web y la móvil. Cualquier inicio de sesión posterior requerirá la confirmación y revocación automática de la sesión previa.\n\n'
                  '5. TRANSACCIONES Y OPERACIONES GESTOPAGO:\n'
                  'Todas las compras de recargas y servicios se procesan en tiempo real contra los servicios autorizados de GestoPago mediante firmas criptográficas seguras AES-CBC. Cada débito requiere confirmación por PIN dinámico enviado al correo registrado.\n\n'
                  '6. DERECHOS ARCO:\n'
                  'Usted tiene derecho al Acceso, Rectificación, Cancelación y Oposición de sus datos personales mediante los canales de soporte del portal bancario.',
                  style: TextStyle(color: textDark, fontSize: 13, height: 1.45),
                ),
              ],
            ),
          ),
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: primaryNavy,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Entendido y Acepto'),
          ),
        ],
      ),
    );
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    if (_birthDate == null) {
      setState(
        () => _error =
            'Selecciona tu fecha de nacimiento (debes tener 18 años o más).',
      );
      return;
    }
    if (_sex == null ||
        _maritalStatus == null ||
        _fields['estado']!.text.trim().isEmpty) {
      setState(
        () => _error =
            'Selecciona sexo, estado civil y completa el estado del domicilio.',
      );
      return;
    }
    if (_hasDualNationality && _secondNationality == null) {
      setState(
        () => _error = 'Selecciona tu segunda nacionalidad del catálogo.',
      );
      return;
    }
    if (!_acceptedPrivacy) {
      setState(
        () => _error = 'Debes aceptar los términos y el aviso de privacidad para continuar.',
      );
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await widget.register({
        'nombre': _value('nombre'),
        'segundoNombre': _nullableValue('segundoNombre'),
        'apellidoPaterno': _value('apellidoPaterno'),
        'apellidoMaterno': _value('apellidoMaterno'),
        'fechaNacimiento': _birthDate!.toIso8601String().substring(0, 10),
        'curp': _value('curp').toUpperCase(),
        'rfc': _value('rfc').toUpperCase(),
        'sexo': _sex,
        'nacionalidad': _computedNationality,
        'estadoCivil': _maritalStatus,
        'correo': _value('correo').toLowerCase(),
        'telefonoMovil': _value('telefonoMovil'),
        'telefonoAlternativo': _nullableValue('telefonoAlternativo'),
        'ocupacion': _value('ocupacion'),
        'empresa': _value('empresa'),
        'ingresoMensual': double.parse(_value('ingresoMensual')),
        'password': _value('password'),
        'domicilio': {
          'calle': _value('calle'),
          'numeroExterior': _value('numeroExterior'),
          'numeroInterior': _nullableValue('numeroInterior'),
          'colonia': _value('colonia'),
          'municipio': _value('municipio'),
          'estado': _value('estado'),
          'codigoPostal': _value('codigoPostal'),
          'pais': _country,
        },
      });
      if (mounted) {
        Navigator.of(context).pop(response['correo'] ?? _value('correo'));
      }
    } catch (exception) {
      setState(
        () => _error = exception.toString().replaceAll('Exception: ', ''),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String? _nullableValue(String key) {
    final value = _value(key);
    return value.isEmpty ? null : value;
  }

  Widget _field(
    String key,
    String label, {
    TextInputType? keyboardType,
    bool obscure = false,
    bool multiline = false,
    String? hint,
  }) {
    final isPasswordField = key == 'password' || key == 'passwordConfirmacion';
    final isPostalField = const {
      'estado',
      'municipio',
      'colonia',
    }.contains(key);
    final isPostalFieldLocked = isPostalField && _postalFieldsLocked;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: _fields[key],
        focusNode: _fieldFocusNodes[key],
        readOnly: isPostalFieldLocked,
        style: const TextStyle(color: textDark, fontWeight: FontWeight.w500),
        keyboardType:
            keyboardType ??
            (multiline ? TextInputType.streetAddress : TextInputType.text),
        maxLines: multiline ? 2 : 1,
        maxLength: _maxLengthFor(key),
        inputFormatters: _inputFormattersFor(key),
        onChanged: (value) {
          if (key == 'codigoPostal') {
            _schedulePostalLookup(value);
          } else if (const {
            'nombre',
            'segundoNombre',
            'apellidoPaterno',
            'apellidoMaterno',
          }.contains(key)) {
            _refreshCurp();
          } else if (key == 'curp') {
            _syncRfcPrefixFromCurp(value);
            _curpAvailabilityError = null;
            if (_curpRequiresMexico && _countryCode != 'MX') {
              final mexico = _countryOptions.firstWhere(
                (country) => country.code == 'MX',
                orElse: () => const _CountryOption('MX', 'México'),
              );
              _applyCountry(mexico);
            }
            if (_secondNationality ==
                nacionalidadDesdeCurp(value, paisDomicilio: _country)) {
              _secondNationality = null;
            }
            setState(() {});
          } else if (key == 'correo') {
            setState(() {
              _emailAvailabilityError = null;
              _error = null;
            });
          } else if (isPasswordField) {
            setState(() {});
          }
        },
        obscureText:
            obscure &&
            (key == 'password' ? !_showPassword : !_showPasswordConfirmation),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          helperText: key == 'curp'
              ? _sex == 'OTRO'
                    ? 'La CURP oficial usa H/M; captura tu CURP oficial para este caso.'
                    : 'Verifica o corrige la homoclave y el dígito con tu CURP oficial.'
              : isPostalFieldLocked
              ? 'Dato obtenido de la consulta postal.'
              : null,
          counterText: '',
          suffixIcon: isPostalFieldLocked
              ? const Icon(Icons.lock_outline, color: kTextMuted)
              : obscure
              ? IconButton(
                  onPressed: () => setState(() {
                    if (key == 'password') {
                      _showPassword = !_showPassword;
                    } else {
                      _showPasswordConfirmation = !_showPasswordConfirmation;
                    }
                  }),
                  icon: Icon(
                    (key == 'password'
                            ? _showPassword
                            : _showPasswordConfirmation)
                        ? Icons.visibility_off
                        : Icons.visibility,
                    color: primaryNavy,
                  ),
                )
              : null,
        ),
        validator: (value) => _validateField(value, key),
        autovalidateMode: _blurredFields.contains(key)
            ? AutovalidateMode.always
            : AutovalidateMode.disabled,
        textCapitalization: key == 'curp' || key == 'rfc'
            ? TextCapitalization.characters
            : (key == 'correo' || key.contains('password')
                  ? TextCapitalization.none
                  : TextCapitalization.words),
      ),
    );
  }

  Widget _section(String title, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            children: [
              Container(
                width: 4,
                height: 18,
                decoration: BoxDecoration(
                  color: accentBlue,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  color: primaryNavy,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        ...children,
      ],
    ),
  );

  Future<bool> _checkDatabaseAvailability({
    required String fieldKey,
    required Future<bool> Function(String) check,
  }) async {
    final value = fieldKey == 'correo'
        ? _value(fieldKey).toLowerCase()
        : _value(fieldKey).toUpperCase();
    setState(() {
      _checkingAvailability = true;
      _error = null;
    });
    try {
      final available = await check(value);
      if (!mounted || _normalizedFieldValue(fieldKey) != value) return false;
      if (!available) {
        setState(() {
          _setAvailabilityError(
            fieldKey,
            fieldKey == 'curp'
                ? 'Esta CURP ya está registrada. Verifica los datos.'
                : 'Este correo ya está registrado. Usa otro correo.',
          );
          _blurredFields.add(fieldKey);
        });
        return false;
      }
      return true;
    } on Exception {
      if (!mounted || _normalizedFieldValue(fieldKey) != value) return false;
      setState(() {
        _setAvailabilityError(
          fieldKey,
          fieldKey == 'curp'
              ? 'No se pudo verificar la CURP en la base de datos. Revisa la conexión e inténtalo de nuevo.'
              : 'No se pudo verificar el correo en la base de datos. Revisa la conexión e inténtalo de nuevo.',
        );
        _blurredFields.add(fieldKey);
      });
      return false;
    } finally {
      if (mounted) setState(() => _checkingAvailability = false);
    }
  }

  String _normalizedFieldValue(String fieldKey) => fieldKey == 'correo'
      ? _value(fieldKey).toLowerCase()
      : _value(fieldKey).toUpperCase();

  void _setAvailabilityError(String fieldKey, String? error) {
    if (fieldKey == 'curp') {
      _curpAvailabilityError = error;
    } else {
      _emailAvailabilityError = error;
    }
  }

  Future<void> _continue() async {
    FocusScope.of(context).unfocus();
    if (_currentStep == 0) _curpAvailabilityError = null;
    if (_currentStep == 1) _emailAvailabilityError = null;
    if (!_formKey.currentState!.validate()) return;

    if (_currentStep == 0 &&
        !await _checkDatabaseAvailability(
          fieldKey: 'curp',
          check: widget.checkCurpAvailability,
        )) {
      return;
    }
    if (_currentStep == 1 &&
        !await _checkDatabaseAvailability(
          fieldKey: 'correo',
          check: widget.checkEmailAvailability,
        )) {
      return;
    }
    if (!mounted) return;
    if (_currentStep < 4) {
      setState(() {
        _currentStep++;
        _error = null;
      });
    } else {
      _submit();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgSurface,
      appBar: AppBar(
        backgroundColor: primaryNavy,
        foregroundColor: Colors.white,
        title: const Text('Apertura de Cuenta Digital'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Volver al inicio de sesión',
          onPressed: _loading ? null : () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(
              MediaQuery.sizeOf(context).width < 460 ? 14 : 24,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780),
              child: Card(
                child: Padding(
                  padding: EdgeInsets.all(
                    MediaQuery.sizeOf(context).width < 460 ? 18 : 28,
                  ),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const PuntoListoLogo(size: 50, borderRadius: 12),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: const [
                                  Text(
                                    'Abre tu cuenta',
                                    style: TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.bold,
                                      color: primaryNavy,
                                    ),
                                  ),
                                  SizedBox(height: 4),
                                  Text(
                                    'Tus credenciales y cuenta bancaria se activarán automáticamente para Web y Móvil.',
                                    style: TextStyle(
                                      color: Color(0xFF68788A),
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        LinearProgressIndicator(
                          value: (_currentStep + 1) / 5,
                          minHeight: 6,
                          borderRadius: BorderRadius.circular(4),
                          color: accentBlue,
                          backgroundColor: kBorderSubtle,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Paso ${_currentStep + 1} de 5 · ${const ['Identidad personal', 'Contacto', 'Domicilio', 'Actividad laboral', 'Seguridad'][_currentStep]}',
                          style: const TextStyle(
                            color: kTextMuted,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 20),
                        if (_currentStep == 0)
                          _section('1. Identidad Personal', [
                            _field(
                              'nombre',
                              'Nombre(s) *',
                              hint: 'Ej. Juan Carlos (solo letras, 2-50 caracteres)',
                            ),
                            _field(
                              'segundoNombre',
                              'Segundo nombre (opcional)',
                              hint: 'Ej. Alejandro (solo letras, máx. 50)',
                            ),
                            _field(
                              'apellidoPaterno',
                              'Apellido paterno *',
                              hint: 'Ej. Pérez (solo letras, 2-50 caracteres)',
                            ),
                            _field(
                              'apellidoMaterno',
                              'Apellido materno *',
                              hint: 'Ej. López (solo letras, 2-50 caracteres)',
                            ),
                            FormField<DateTime>(
                              autovalidateMode:
                                  AutovalidateMode.onUserInteraction,
                              validator: (_) => _birthDate == null
                                  ? 'Selecciona tu fecha de nacimiento (mayor de 18 años).'
                                  : null,
                              builder: (fieldState) => Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: primaryNavy,
                                      side: BorderSide(
                                        color: fieldState.hasError
                                            ? kErrorFg
                                            : kBorderSubtle,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 14,
                                        horizontal: 16,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    onPressed: _loading
                                        ? null
                                        : () async {
                                            await _selectBirthDate();
                                            fieldState.didChange(_birthDate);
                                          },
                                    icon: const Icon(
                                      Icons.calendar_month,
                                      color: accentBlue,
                                    ),
                                    label: Text(
                                      _birthDate == null
                                          ? 'Seleccionar fecha de nacimiento (Mayor de 18 años) *'
                                          : 'Fecha de nacimiento: ${_birthDate!.toIso8601String().substring(0, 10)}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  if (fieldState.hasError) ...[
                                    const SizedBox(height: 6),
                                    Padding(
                                      padding: const EdgeInsets.only(left: 12),
                                      child: Text(
                                        fieldState.errorText!,
                                        style: const TextStyle(
                                          color: kErrorFg,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            DropdownButtonFormField<String>(
                              initialValue: _sex,
                              decoration: InputDecoration(
                                labelText: 'Sexo *',
                                filled: true,
                                fillColor: Colors.white,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 'FEMENINO',
                                  child: Text('Femenino'),
                                ),
                                DropdownMenuItem(
                                  value: 'MASCULINO',
                                  child: Text('Masculino'),
                                ),
                                DropdownMenuItem(
                                  value: 'OTRO',
                                  child: Text('Otro'),
                                ),
                              ],
                              onChanged: _loading
                                  ? null
                                  : (value) {
                                      setState(() => _sex = value);
                                      _refreshCurp();
                                    },
                              autovalidateMode:
                                  AutovalidateMode.onUserInteraction,
                              validator: (value) => value == null
                                  ? 'Selecciona una opción.'
                                  : null,
                            ),
                            const SizedBox(height: 14),
                            DropdownButtonFormField<String>(
                              isExpanded: true,
                              initialValue: _birthState,
                              decoration: const InputDecoration(
                                labelText: 'Entidad de nacimiento (para calcular CURP) *',
                              ),
                              items: [
                                ...estadosParaPais('México').map(
                                  (state) => DropdownMenuItem(
                                    value: state,
                                    child: Text(state),
                                  ),
                                ),
                                const DropdownMenuItem(
                                  value: 'Nacido en el extranjero',
                                  child: Text('Nacido en el extranjero'),
                                ),
                              ],
                              onChanged: _loading
                                  ? null
                                  : (value) {
                                      setState(() => _birthState = value);
                                      _refreshCurp();
                                    },
                              autovalidateMode:
                                  AutovalidateMode.onUserInteraction,
                              validator: (value) => value == null
                                  ? 'Selecciona tu entidad de nacimiento.'
                                  : null,
                            ),
                            const SizedBox(height: 14),
                            _field(
                              'curp',
                              'CURP sugerida automáticamente *',
                              hint: 'Se genera con tus datos; puedes corregirla si difiere de la oficial',
                            ),
                            _field(
                              'rfc',
                              'RFC *',
                              hint: 'Los primeros 10 caracteres se copian de la CURP; completa la homoclave.',
                            ),
                            const SizedBox(height: 14),
                            DropdownButtonFormField<String>(
                              initialValue: _maritalStatus,
                              decoration: InputDecoration(
                                labelText: 'Estado civil *',
                                filled: true,
                                fillColor: Colors.white,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 'SOLTERO',
                                  child: Text('Soltero/a'),
                                ),
                                DropdownMenuItem(
                                  value: 'CASADO',
                                  child: Text('Casado/a'),
                                ),
                                DropdownMenuItem(
                                  value: 'DIVORCIADO',
                                  child: Text('Divorciado/a'),
                                ),
                                DropdownMenuItem(
                                  value: 'VIUDO',
                                  child: Text('Viudo/a'),
                                ),
                                DropdownMenuItem(
                                  value: 'UNION_LIBRE',
                                  child: Text('Unión libre'),
                                ),
                              ],
                              onChanged: _loading
                                  ? null
                                  : (value) =>
                                        setState(() => _maritalStatus = value),
                              autovalidateMode:
                                  AutovalidateMode.onUserInteraction,
                              validator: (value) => value == null
                                  ? 'Selecciona una opción.'
                                  : null,
                            ),
                          ]),
                        if (_currentStep == 1)
                          _section('2. Contacto Directo', [
                            _field(
                              'correo',
                              'Correo electrónico (Será tu usuario de acceso) *',
                              hint: 'Ej. usuario@correo.com (máx. 100, sin espacios)',
                              keyboardType: TextInputType.emailAddress,
                            ),
                            _field(
                              'telefonoMovil',
                              'Teléfono móvil (10 dígitos para notificaciones) *',
                              hint:
                                  'Ej. 5512345678 (solo 10 dígitos numéricos)',
                              keyboardType: TextInputType.phone,
                            ),
                            _field(
                              'telefonoAlternativo',
                              'Teléfono alternativo (opcional)',
                              hint:
                                  'Ej. 4731234567 (solo números, 7-15 dígitos)',
                              keyboardType: TextInputType.phone,
                            ),
                          ]),
                        if (_currentStep == 2)
                          _section('3. Domicilio Particular y Nacionalidad', [
                            DropdownButtonFormField<String>(
                              isExpanded: true,
                              key: ValueKey('country-$_countryCode'),
                              initialValue: _countryCode,
                              decoration: InputDecoration(
                                labelText: 'País *',
                                helperText: _curpRequiresMexico
                                    ? 'México se fija según la entidad de nacimiento de la CURP.'
                                    : _countriesLoading
                                    ? 'Cargando catálogo de países...'
                                    : '${_countryOptions.length} países disponibles',
                              ),
                              items: _countryOptions
                                  .map(
                                    (country) => DropdownMenuItem(
                                      value: country.code,
                                      child: Text(country.name),
                                    ),
                                  )
                                  .toList(),
                              onChanged: _loading || _curpRequiresMexico
                                  ? null
                                  : (value) => _onCountryChanged(
                                      value == null
                                          ? null
                                          : _countryOptions.firstWhere(
                                              (country) =>
                                                  country.code == value,
                                            ),
                                    ),
                              autovalidateMode:
                                  AutovalidateMode.onUserInteraction,
                              validator: (value) =>
                                  value == null ? 'Selecciona un país.' : null,
                            ),
                            if (_countriesError != null) ...[
                              const SizedBox(height: 6),
                              _RegistrationError(message: _countriesError!),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: _countriesLoading
                                      ? null
                                      : _loadCountries,
                                  child: const Text('Volver a intentar'),
                                ),
                              ),
                            ],
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: kSurfaceSoft,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: kBorderSubtle),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    _computedNationality == 'Mexicana'
                                        ? Icons.lock_outline
                                        : Icons.flag_outlined,
                                    color: primaryNavy,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Nacionalidad (determinada por CURP y datos de registro)',
                                          style: TextStyle(
                                            color: kTextMuted,
                                            fontSize: 11,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        const Text(
                                          'Asignada automáticamente; no editable.',
                                          style: TextStyle(
                                            color: kTextMuted,
                                            fontSize: 11,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          _computedNationality,
                                          style: const TextStyle(
                                            color: primaryNavy,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 14,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              value: _hasDualNationality,
                              activeColor: primaryNavy,
                              controlAffinity: ListTileControlAffinity.leading,
                              title: const Text(
                                '¿Tiene doble nacionalidad?',
                                style: TextStyle(
                                  color: textDark,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              onChanged: _loading
                                  ? null
                                  : (val) => setState(() {
                                      _hasDualNationality = val ?? false;
                                      if (!_hasDualNationality) {
                                        _secondNationality = null;
                                      }
                                    }),
                            ),
                            if (_hasDualNationality) ...[
                              const SizedBox(height: 6),
                              DropdownButtonFormField<String>(
                                isExpanded: true,
                                key: ValueKey('second-nat-$_country'),
                                initialValue: _secondNationality,
                                decoration: const InputDecoration(
                                  labelText: 'Segunda nacionalidad *',
                                ),
                                items: kNacionalidadesCatalogo
                                    .where(
                                      (n) =>
                                          n !=
                                          nacionalidadDesdeCurp(
                                            _fields['curp']!.text,
                                            paisDomicilio: _country,
                                          ),
                                    )
                                    .map(
                                      (n) => DropdownMenuItem(
                                        value: n,
                                        child: Text(n),
                                      ),
                                    )
                                    .toList(),
                                onChanged: _loading
                                    ? null
                                    : (val) => setState(
                                        () => _secondNationality = val,
                                      ),
                                autovalidateMode:
                                    AutovalidateMode.onUserInteraction,
                                validator: (val) =>
                                    _hasDualNationality && val == null
                                    ? 'Selecciona tu segunda nacionalidad.'
                                    : null,
                              ),
                            ],
                            const SizedBox(height: 14),
                            _field(
                              'codigoPostal',
                              _countryCode == 'MX'
                                  ? 'Código postal (5 dígitos) *'
                                  : 'Código postal *',
                              hint: _countryCode == 'MX'
                                  ? 'Ingresa primero el código postal para completar el domicilio'
                                  : 'Ingresa el código postal para intentar completar el domicilio',
                              keyboardType: _countryCode == 'MX'
                                  ? TextInputType.number
                                  : TextInputType.text,
                            ),
                            if (_postalLookupLoading)
                              const Padding(
                                padding: EdgeInsets.only(bottom: 14),
                                child: LinearProgressIndicator(),
                              )
                            else if (_postalLookupMessage != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 14),
                                child: Text(
                                  _postalLookupMessage!,
                                  style: TextStyle(
                                    color: _postalFieldsLocked
                                        ? kSuccessFg
                                        : kErrorFg,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            _field(
                              'estado',
                              'Estado / Entidad Federativa *',
                              hint: 'Se completa con el código postal; puedes corregirlo',
                            ),
                            const SizedBox(height: 14),
                            _field(
                              'municipio',
                              'Municipio o Alcaldía *',
                              hint: 'Ej. Guanajuato (solo letras, 2-100 caracteres)',
                            ),
                            _field(
                              'colonia',
                              'Colonia *',
                              hint: 'Se completa con el código postal; puedes corregirla',
                            ),
                            _field(
                              'calle',
                              'Calle *',
                              hint: 'Ej. Av. Juárez (2-100 caracteres)',
                            ),
                            _field(
                              'numeroExterior',
                              'Número exterior *',
                              hint: 'Ej. 124-A (1-20 caracteres)',
                            ),
                            _field(
                              'numeroInterior',
                              'Número interior (opcional)',
                              hint: 'Ej. Depto 4B (máx. 20 caracteres)',
                            ),
                          ]),
                        if (_currentStep == 3)
                          _section('4. Actividad Laboral e Ingresos', [
                            DropdownButtonFormField<String>(
                              isExpanded: true,
                              initialValue: _fields['ocupacion']!.text.isEmpty
                                  ? null
                                  : _fields['ocupacion']!.text,
                              decoration: const InputDecoration(
                                labelText: 'Ocupación o Profesión *',
                              ),
                              items: kOcupacionesCatalogo
                                  .map(
                                    (occupation) => DropdownMenuItem(
                                      value: occupation,
                                      child: Text(occupation),
                                    ),
                                  )
                                  .toList(),
                              onChanged: _loading
                                  ? null
                                  : (value) {
                                      _fields['ocupacion']!.text = value ?? '';
                                      setState(() {});
                                    },
                              autovalidateMode:
                                  AutovalidateMode.onUserInteraction,
                              validator: (value) =>
                                  value == null || value.isEmpty
                                  ? 'Selecciona una ocupación del catálogo.'
                                  : null,
                            ),
                            const SizedBox(height: 14),
                            _field(
                              'empresa',
                              'Empresa o Lugar de Trabajo *',
                              hint: 'Ej. Soluciones Digitales S.A. (2-100 caracteres)',
                            ),
                            DropdownButtonFormField<String>(
                              isExpanded: true,
                              initialValue:
                                  _fields['ingresoMensual']!.text.isEmpty
                                  ? null
                                  : _fields['ingresoMensual']!.text,
                              decoration: const InputDecoration(
                                labelText:
                                    'Ingreso mensual estimado (catálogo) *',
                                helperText: 'Selecciona el monto aproximado del catálogo.',
                              ),
                              items: kIngresosMensualesCatalogo
                                  .map(
                                    (amount) => DropdownMenuItem(
                                      value: amount.toString(),
                                      child: Text(
                                        '\$${amount.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')} MXN',
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: _loading
                                  ? null
                                  : (value) {
                                      _fields['ingresoMensual']!.text =
                                          value ?? '';
                                      setState(() {});
                                    },
                              validator: (value) =>
                                  value == null || value.isEmpty
                                  ? 'Selecciona un ingreso mensual del catálogo.'
                                  : _validateField(value, 'ingresoMensual'),
                            ),
                          ]),
                        if (_currentStep == 4)
                          _section('5. Credenciales de Seguridad', [
                            _field(
                              'password',
                              'Contraseña de acceso *',
                              hint: '8-64 caracteres con mayúscula, minúscula, número y símbolo',
                              obscure: true,
                            ),
                            _field(
                              'passwordConfirmacion',
                              'Confirmar contraseña *',
                              hint: 'Repite exactamente la misma contraseña',
                              obscure: true,
                            ),
                            PasswordRequirementsList(
                              password: _fields['password']!.text,
                              confirmation:
                                  _fields['passwordConfirmacion']!.text,
                            ),
                          ]),
                        if (_currentStep == 4) const SizedBox(height: 8),
                        if (_currentStep == 4)
                          Material(
                            color: const Color(0xFFF8FAFC),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: const BorderSide(color: Color(0xFFE2E8F0)),
                            ),
                            child: Column(
                              children: [
                                CheckboxListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  value: _acceptedPrivacy,
                                  activeColor: primaryNavy,
                                  onChanged: _loading
                                      ? null
                                      : (value) => setState(
                                          () =>
                                              _acceptedPrivacy = value ?? false,
                                        ),
                                  title: const Text(
                                    'He leído y acepto los Términos, Condiciones de Apertura y el Aviso de Privacidad Institucional.',
                                    style: TextStyle(
                                      color: textDark,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  controlAffinity:
                                      ListTileControlAffinity.leading,
                                ),
                                Padding(
                                  padding: const EdgeInsets.only(
                                    left: 48,
                                    bottom: 10,
                                    right: 12,
                                  ),
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: TextButton.icon(
                                      style: TextButton.styleFrom(
                                        foregroundColor: accentBlue,
                                        padding: EdgeInsets.zero,
                                      ),
                                      onPressed: _showTermsAndConditions,
                                      icon: const Icon(
                                        Icons.description_outlined,
                                        size: 18,
                                      ),
                                      label: const Text(
                                        'Consultar términos y condiciones legales completos',
                                        style: TextStyle(
                                          fontSize: 12,
                                          decoration: TextDecoration.underline,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (_error != null) ...[
                          const SizedBox(height: 16),
                          _RegistrationError(message: _error!),
                        ],
                        const SizedBox(height: 20),
                        Row(
                          children: [
                            if (_currentStep > 0)
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: _loading || _checkingAvailability
                                      ? null
                                      : () => setState(() {
                                          _currentStep--;
                                          _error = null;
                                        }),
                                  child: const Text('Anterior'),
                                ),
                              ),
                            if (_currentStep > 0) const SizedBox(width: 12),
                            Expanded(
                              child: FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: _currentStep == 4
                                      ? goldAccent
                                      : primaryNavy,
                                  foregroundColor: _currentStep == 4
                                      ? textDark
                                      : Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 16,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                onPressed: _loading || _checkingAvailability
                                    ? null
                                    : _continue,
                                child: _loading || _checkingAvailability
                                    ? Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const SizedBox.square(
                                            dimension: 20,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: textDark,
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Text(
                                            _checkingAvailability
                                                ? (_currentStep == 0
                                                      ? 'Verificando CURP...'
                                                      : 'Verificando correo...')
                                                : 'Creando cuenta...',
                                          ),
                                        ],
                                      )
                                    : Text(
                                        _currentStep == 4
                                            ? 'Crear cuenta'
                                            : 'Continuar',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CountryOption {
  const _CountryOption(this.code, this.name);

  final String code;
  final String name;
}

String resolverMunicipioCodigoPostal(
  String codigoPostal, {
  String? municipioReportado,
  required String localidad,
}) {
  const municipiosPorCodigoPostal = {
    '37800': 'Dolores Hidalgo',
    '37810': 'Dolores Hidalgo',
  };
  return municipiosPorCodigoPostal[codigoPostal] ??
      (municipioReportado?.isNotEmpty == true
          ? municipioReportado!
          : localidad);
}

const List<String> kOcupacionesCatalogo = [
  'Abogado',
  'Administrador',
  'Agricultor',
  'Albañil',
  'Analista',
  'Arquitecto',
  'Artista',
  'Comerciante',
  'Contador',
  'Cocinero',
  'Dentista',
  'Diseñador',
  'Docente',
  'Enfermero',
  'Estudiante',
  'Empleado administrativo',
  'Empresario',
  'Ingeniero',
  'Investigador',
  'Jornalero',
  'Mecánico',
  'Médico',
  'Mensajero',
  'Obrero',
  'Oficinista',
  'Operador',
  'Policía',
  'Programador',
  'Psicólogo',
  'Secretario',
  'Técnico',
  'Vendedor',
  'Veterinario',
  'Otro',
];

const List<int> kIngresosMensualesCatalogo = [
  1000,
  2500,
  5000,
  7500,
  10000,
  15000,
  20000,
  30000,
  50000,
  75000,
  100000,
  150000,
  200000,
  500000,
];

final RegExp _localityPattern = RegExp(
  r"^[\p{L}\p{M}0-9\s.,'’()\-]+$",
  unicode: true,
);

String? calcularCurp({
  required String nombres,
  required String segundoNombre,
  required String apellidoPaterno,
  required String apellidoMaterno,
  required DateTime? fechaNacimiento,
  required String? sexo,
  required String? entidadNacimiento,
}) {
  if (fechaNacimiento == null ||
      sexo == null ||
      (sexo != 'FEMENINO' && sexo != 'MASCULINO') ||
      entidadNacimiento == null) {
    return null;
  }

  final paterno = _curpName(apellidoPaterno);
  final materno = _curpName(apellidoMaterno);
  final allGivenNames = '$nombres $segundoNombre'
      .trim()
      .split(RegExp(r'\s+'))
      .where(
        (name) =>
            name.isNotEmpty && !_curpParticles.contains(name.toUpperCase()),
      )
      .toList();
  if (paterno.isEmpty || materno.isEmpty || allGivenNames.isEmpty) return null;

  final givenNames = allGivenNames
      .map(_normalizeCurpCharacters)
      .where((name) => name.isNotEmpty)
      .toList();
  if (givenNames.isEmpty) return null;
  final selectedGivenName =
      givenNames.length > 1 &&
          (givenNames.first == 'JOSE' || givenNames.first == 'MARIA')
      ? givenNames[1]
      : givenNames.first;
  if (selectedGivenName.isEmpty) return null;

  final stateCode = _curpStateCodes[entidadNacimiento];
  if (stateCode == null) return null;
  final date = fechaNacimiento;
  final datePart =
      '${(date.year % 100).toString().padLeft(2, '0')}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}';
  final sexCode = sexo == 'FEMENINO' ? 'M' : 'H';
  final firstFour = [
    paterno[0],
    _firstVowelAfterInitial(paterno),
    materno[0],
    selectedGivenName[0],
  ].join();
  final internalConsonants = [
    _firstInternalConsonant(paterno),
    _firstInternalConsonant(materno),
    _firstInternalConsonant(selectedGivenName),
  ].join();
  final homoclave = date.year < 2000 ? '0' : 'A';
  final prefix =
      '$firstFour$datePart$sexCode$stateCode$internalConsonants$homoclave';
  if (prefix.length != 17) return null;
  final sum = List<int>.generate(17, (index) {
    final value = _curpAlphabet.indexOf(prefix[index]);
    return value * (18 - index);
  }).fold<int>(0, (total, value) => total + value);
  final checkDigit = (10 - sum % 10) % 10;
  return '$prefix$checkDigit';
}

const Set<String> _curpParticles = {
  'DA',
  'DAS',
  'DE',
  'DEL',
  'DER',
  'DI',
  'DIE',
  'DD',
  'EL',
  'LA',
  'LAS',
  'LOS',
  'LE',
  'LES',
  'MAC',
  'MC',
  'VAN',
  'VON',
  'Y',
};

const String _curpAlphabet = '0123456789ABCDEFGHIJKLMNÑOPQRSTUVWXYZ';

const Map<String, String> _curpStateCodes = {
  'Aguascalientes': 'AS',
  'Baja California': 'BC',
  'Baja California Sur': 'BS',
  'Campeche': 'CC',
  'Chiapas': 'CS',
  'Chihuahua': 'CH',
  'Ciudad de México': 'DF',
  'Coahuila': 'CL',
  'Colima': 'CM',
  'Durango': 'DG',
  'Estado de México': 'MC',
  'Guanajuato': 'GT',
  'Guerrero': 'GR',
  'Hidalgo': 'HG',
  'Jalisco': 'JC',
  'Michoacán': 'MN',
  'Morelos': 'MS',
  'Nayarit': 'NT',
  'Nuevo León': 'NL',
  'Oaxaca': 'OC',
  'Puebla': 'PL',
  'Querétaro': 'QT',
  'Quintana Roo': 'QR',
  'San Luis Potosí': 'SP',
  'Sinaloa': 'SL',
  'Sonora': 'SR',
  'Tabasco': 'TC',
  'Tamaulipas': 'TS',
  'Tlaxcala': 'TL',
  'Veracruz': 'VZ',
  'Yucatán': 'YN',
  'Zacatecas': 'ZS',
  'Nacido en el extranjero': 'NE',
};

String nacionalidadDesdeCurp(String? curp, {required String paisDomicilio}) {
  final normalized = curp?.trim().toUpperCase() ?? '';
  if (!RegExp(r'^[A-Z]{4}\d{6}[HM][A-Z]{5}[A-Z0-9]\d$').hasMatch(normalized)) {
    return 'Pendiente de CURP';
  }
  if (curpIndicaNacimientoMexico(normalized)) {
    return 'Mexicana';
  }
  return nacionalidadParaPais(paisDomicilio);
}

bool curpIndicaNacimientoMexico(String? curp) {
  final normalized = curp?.trim().toUpperCase() ?? '';
  if (!RegExp(r'^[A-Z]{4}\d{6}[HM][A-Z]{5}[A-Z0-9]\d$').hasMatch(normalized)) {
    return false;
  }
  final stateCode = normalized.substring(11, 13);
  return stateCode != 'NE' && _curpStateCodes.values.contains(stateCode);
}

String _curpName(String value) {
  final normalized = _normalizeCurpCharacters(value);
  final words = normalized
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty && !_curpParticles.contains(word))
      .toList();
  return words.join();
}

String _normalizeCurpCharacters(String value) => value
    .toUpperCase()
    .replaceAll(RegExp('[ÁÀÄÂ]'), 'A')
    .replaceAll(RegExp('[ÉÈËÊ]'), 'E')
    .replaceAll(RegExp('[ÍÌÏÎ]'), 'I')
    .replaceAll(RegExp('[ÓÒÖÔ]'), 'O')
    .replaceAll(RegExp('[ÚÙÜÛ]'), 'U')
    .replaceAll('Ñ', 'X')
    .replaceAll(RegExp(r'[^A-Z]'), '');

String _firstVowelAfterInitial(String name) {
  for (var index = 1; index < name.length; index++) {
    if ('AEIOU'.contains(name[index])) return name[index];
  }
  return 'X';
}

String _firstInternalConsonant(String name) {
  for (var index = 1; index < name.length; index++) {
    if (RegExp(r'^[B-DF-HJ-NP-TV-Z]$').hasMatch(name[index])) {
      return name[index];
    }
  }
  return 'X';
}

class _RegistrationError extends StatelessWidget {
  const _RegistrationError({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFFFF0EF),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0xFFFFD1CC)),
    ),
    child: Row(
      children: [
        const Icon(Icons.error_outline, color: Color(0xFFB42318)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            message,
            style: const TextStyle(
              color: Color(0xFF8F1D14),
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    ),
  );
}

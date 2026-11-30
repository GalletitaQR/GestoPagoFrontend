import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

class RegistrationPage extends StatefulWidget {
  const RegistrationPage({
    required this.apiUrl,
    required this.register,
    super.key,
  });

  final String apiUrl;
  final Future<Map<String, dynamic>> Function(Map<String, dynamic>) register;

  @override
  State<RegistrationPage> createState() => _RegistrationPageState();
}

class _RegistrationPageState extends State<RegistrationPage> {
  final _formKey = GlobalKey<FormState>();
  final Map<String, TextEditingController> _fields = {
    for (final name in _fieldNames) name: TextEditingController(),
  };
  String? _sex;
  String? _maritalStatus;
  String _country = 'México';
  String? _state;
  bool _hasDualNationality = false;
  String? _secondNationality;
  DateTime? _birthDate;
  bool _acceptedPrivacy = false;
  bool _loading = false;
  String? _error;
  bool _showPassword = false;
  bool _showPasswordConfirmation = false;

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
    final primary = nacionalidadParaPais(_country);
    if (_hasDualNationality && _secondNationality != null && _secondNationality!.isNotEmpty) {
      return '$primary y $_secondNationality';
    }
    return primary;
  }

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    for (final controller in _fields.values) {
      controller.dispose();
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
        if (upper.length != 18) {
          return 'La CURP debe tener exactamente 18 caracteres.';
        }
        if (!RegExp(r'^[A-Z]{4}\d{6}[HM][A-Z]{5}[A-Z0-9]\d$').hasMatch(upper)) {
          return 'CURP inválida; solo alfanuméricos sin símbolos (ej. AAAA000000HAAAAAA0).';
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

      case 'nacionalidad':
        if (value.length < 2 || value.length > 50) {
          return 'Debe tener entre 2 y 50 caracteres.';
        }
        if (!RegExp(r'^[a-zA-ZáéíóúÁÉÍÓÚñÑüÜ\s]+$').hasMatch(value)) {
          return 'La nacionalidad solo permite letras y espacios.';
        }
        break;

      case 'correo':
        if (value.length > 100) {
          return 'El correo no puede exceder 100 caracteres.';
        }
        if (!RegExp(r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$').hasMatch(value)) {
          return 'Escribe un correo electrónico válido.';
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
        if (!RegExp(r'^\d{5}$').hasMatch(value)) {
          return 'El código postal debe contener exactamente 5 dígitos.';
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
        if (amount == null || !amount.isFinite || amount <= 0 || amount > 99999999.99) {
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
        if (!RegExp(r'(?=.*[@$!%*?&!#%&\x27()*+,\-./:;<=>?@\[\]^_`{|}~])').hasMatch(value)) {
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
        if (value.length < 2 || value.length > 100) {
          return 'La colonia debe tener entre 2 y 100 caracteres.';
        }
        if (!RegExp(r'^[a-zA-Z0-9áéíóúÁÉÍÓÚñÑüÜ\s.,-]+$').hasMatch(value)) {
          return 'La colonia contiene caracteres no permitidos.';
        }
        break;

      case 'municipio':
        if (value.length < 2 || value.length > 100) {
          return 'El municipio debe tener entre 2 y 100 caracteres.';
        }
        if (!RegExp(r'^[a-zA-ZáéíóúÁÉÍÓÚñÑüÜ\s.-]+$').hasMatch(value)) {
          return 'El municipio solo debe contener letras y espacios.';
        }
        break;
    }
    return null;
  }

  int _maxLengthFor(String key) => switch (key) {
    'nombre' || 'segundoNombre' || 'apellidoPaterno' || 'apellidoMaterno' || 'nacionalidad' => 50,
    'curp' => 18,
    'rfc' => 13,
    'correo' => 100,
    'telefonoMovil' => 10,
    'telefonoAlternativo' => 15,
    'codigoPostal' => 5,
    'numeroExterior' || 'numeroInterior' => 20,
    'ingresoMensual' => 11,
    'password' || 'passwordConfirmacion' => 64,
    'calle' || 'colonia' || 'municipio' || 'ocupacion' || 'empresa' => 100,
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
      'telefonoMovil' || 'telefonoAlternativo' || 'codigoPostal' => [
        FilteringTextInputFormatter.digitsOnly,
        limit,
      ],
      'ingresoMensual' => [
        DecimalInputFormatter(),
        limit,
      ],
      'correo' => [
        FilteringTextInputFormatter.deny(RegExp(r'\s')),
        limit,
      ],
      'municipio' => [
        FilteringTextInputFormatter.allow(RegExp(r'[a-zA-ZáéíóúÁÉÍÓÚñÑüÜ\s.-]')),
        limit,
      ],
      'numeroExterior' || 'numeroInterior' => [
        FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9\s/-]')),
        limit,
      ],
      'calle' => [
        FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9áéíóúÁÉÍÓÚñÑüÜ\s.,#-]')),
        limit,
      ],
      'colonia' || 'empresa' => [
        FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9áéíóúÁÉÍÓÚñÑüÜ\s.,-]')),
        limit,
      ],
      _ => [limit],
    };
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
                  style: TextStyle(fontWeight: FontWeight.bold, color: primaryNavy),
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
      setState(() => _error = 'Selecciona tu fecha de nacimiento (debes tener 18 años o más).');
      return;
    }
    if (_sex == null || _maritalStatus == null || _state == null) {
      setState(() => _error = 'Selecciona sexo, estado civil y entidad federativa.');
      return;
    }
    if (_hasDualNationality && _secondNationality == null) {
      setState(() => _error = 'Selecciona tu segunda nacionalidad del catálogo.');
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
          'estado': _state,
          'codigoPostal': _value('codigoPostal'),
          'pais': _country,
        },
      });
      if (mounted) {
        Navigator.of(context).pop(response['correo'] ?? _value('correo'));
      }
    } catch (exception) {
      setState(() => _error = exception.toString().replaceAll('Exception: ', ''));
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: _fields[key],
        style: const TextStyle(color: textDark, fontWeight: FontWeight.w500),
        keyboardType:
            keyboardType ??
            (multiline ? TextInputType.streetAddress : TextInputType.text),
        maxLines: multiline ? 2 : 1,
        maxLength: _maxLengthFor(key),
        inputFormatters: _inputFormattersFor(key),
        onChanged: isPasswordField ? (_) => setState(() {}) : null,
        obscureText:
            obscure &&
            (key == 'password'
                ? !_showPassword
                : !_showPasswordConfirmation),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          counterText: '',
          suffixIcon: obscure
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
            padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 460 ? 14 : 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780),
              child: Card(
                child: Padding(
                  padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 460 ? 18 : 28),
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
                                  style: TextStyle(color: Color(0xFF68788A), fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      _section('1. Identidad Personal', [
                        _field('nombre', 'Nombre(s) *', hint: 'Ej. Juan Carlos (solo letras, 2-50 caracteres)'),
                        _field('segundoNombre', 'Segundo nombre (opcional)', hint: 'Ej. Alejandro (solo letras, máx. 50)'),
                        _field('apellidoPaterno', 'Apellido paterno *', hint: 'Ej. Pérez (solo letras, 2-50 caracteres)'),
                        _field('apellidoMaterno', 'Apellido materno *', hint: 'Ej. López (solo letras, 2-50 caracteres)'),
                        FormField<DateTime>(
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
                                    color: fieldState.hasError ? kErrorFg : kBorderSubtle,
                                  ),
                                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                ),
                                onPressed: _loading
                                    ? null
                                    : () async {
                                        await _selectBirthDate();
                                        fieldState.didChange(_birthDate);
                                      },
                                icon: const Icon(Icons.calendar_month, color: accentBlue),
                                label: Text(
                                  _birthDate == null
                                      ? 'Seleccionar fecha de nacimiento (Mayor de 18 años) *'
                                      : 'Fecha de nacimiento: ${_birthDate!.toIso8601String().substring(0, 10)}',
                                  style: const TextStyle(fontWeight: FontWeight.w600),
                                ),
                              ),
                              if (fieldState.hasError) ...[
                                const SizedBox(height: 6),
                                Padding(
                                  padding: const EdgeInsets.only(left: 12),
                                  child: Text(
                                    fieldState.errorText!,
                                    style: const TextStyle(color: kErrorFg, fontSize: 12),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        _field('curp', 'CURP', hint: 'Ej. PELJ950520HGTXR09 (18 alfanuméricos, sin símbolos)'),
                        _field('rfc', 'RFC *', hint: 'Ej. PELJ950520XXX (12-13 alfanuméricos, sin símbolos)'),
                        DropdownButtonFormField<String>(
                          initialValue: _sex,
                          decoration: InputDecoration(
                            labelText: 'Sexo *',
                            filled: true,
                            fillColor: Colors.white,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          items: const [
                            DropdownMenuItem(value: 'FEMENINO', child: Text('Femenino')),
                            DropdownMenuItem(value: 'MASCULINO', child: Text('Masculino')),
                            DropdownMenuItem(value: 'OTRO', child: Text('Otro')),
                          ],
                          onChanged: _loading ? null : (value) => setState(() => _sex = value),
                          validator: (value) => value == null ? 'Selecciona una opción.' : null,
                        ),
                        const SizedBox(height: 14),
                        DropdownButtonFormField<String>(
                          initialValue: _maritalStatus,
                          decoration: InputDecoration(
                            labelText: 'Estado civil *',
                            filled: true,
                            fillColor: Colors.white,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          items: const [
                            DropdownMenuItem(value: 'SOLTERO', child: Text('Soltero/a')),
                            DropdownMenuItem(value: 'CASADO', child: Text('Casado/a')),
                            DropdownMenuItem(value: 'DIVORCIADO', child: Text('Divorciado/a')),
                            DropdownMenuItem(value: 'VIUDO', child: Text('Viudo/a')),
                            DropdownMenuItem(value: 'UNION_LIBRE', child: Text('Unión libre')),
                          ],
                          onChanged: _loading ? null : (value) => setState(() => _maritalStatus = value),
                          validator: (value) => value == null ? 'Selecciona una opción.' : null,
                        ),
                      ]),
                      _section('2. Contacto Directo', [
                        _field('correo', 'Correo electrónico (Será tu usuario de acceso) *', hint: 'Ej. usuario@correo.com (máx. 100, sin espacios)', keyboardType: TextInputType.emailAddress),
                        _field('telefonoMovil', 'Teléfono móvil (10 dígitos para notificaciones) *', hint: 'Ej. 5512345678 (solo 10 dígitos numéricos)', keyboardType: TextInputType.phone),
                        _field('telefonoAlternativo', 'Teléfono alternativo (opcional)', hint: 'Ej. 4731234567 (solo números, 7-15 dígitos)', keyboardType: TextInputType.phone),
                      ]),
                      _section('3. Domicilio Particular y Nacionalidad', [
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: _country,
                          decoration: const InputDecoration(labelText: 'País *'),
                          items: kPaisesCatalogo
                              .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                              .toList(),
                          onChanged: _loading
                              ? null
                              : (value) {
                                  if (value == null) return;
                                  setState(() {
                                    _country = value;
                                    _state = null;
                                    if (_secondNationality == nacionalidadParaPais(value)) {
                                      _secondNationality = null;
                                    }
                                  });
                                },
                          validator: (value) => value == null ? 'Selecciona un país.' : null,
                        ),
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: kSurfaceSoft,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: kBorderSubtle),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.flag_outlined, color: primaryNavy, size: 20),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Nacionalidad (asignada según país seleccionado)',
                                      style: TextStyle(color: kTextMuted, fontSize: 11),
                                    ),
                                    const SizedBox(height: 2),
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
                            style: TextStyle(color: textDark, fontSize: 14, fontWeight: FontWeight.w600),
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
                            decoration: const InputDecoration(labelText: 'Segunda nacionalidad *'),
                            items: kNacionalidadesCatalogo
                                .where((n) => n != nacionalidadParaPais(_country))
                                .map((n) => DropdownMenuItem(value: n, child: Text(n)))
                                .toList(),
                            onChanged: _loading ? null : (val) => setState(() => _secondNationality = val),
                            validator: (val) => _hasDualNationality && val == null
                                ? 'Selecciona tu segunda nacionalidad.'
                                : null,
                          ),
                        ],
                        const SizedBox(height: 14),
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          key: ValueKey('state-$_country'),
                          initialValue: _state,
                          decoration: const InputDecoration(labelText: 'Estado / Entidad Federativa *'),
                          items: estadosParaPais(_country)
                              .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                              .toList(),
                          onChanged: _loading ? null : (value) => setState(() => _state = value),
                          validator: (value) => value == null ? 'Selecciona una entidad federativa.' : null,
                        ),
                        const SizedBox(height: 14),
                        _field('municipio', 'Municipio o Alcaldía *', hint: 'Ej. Guanajuato (solo letras, 2-100 caracteres)'),
                        _field('calle', 'Calle *', hint: 'Ej. Av. Juárez (2-100 caracteres)'),
                        _field('numeroExterior', 'Número exterior *', hint: 'Ej. 124-A (1-20 caracteres)'),
                        _field('numeroInterior', 'Número interior (opcional)', hint: 'Ej. Depto 4B (máx. 20 caracteres)'),
                        _field('colonia', 'Colonia *', hint: 'Ej. Centro (2-100 caracteres)'),
                        _field('codigoPostal', 'Código postal (5 dígitos) *', hint: 'Ej. 36000 (5 dígitos numéricos)', keyboardType: TextInputType.number),
                      ]),
                      _section('4. Actividad Laboral e Ingresos', [
                        _field('ocupacion', 'Ocupación o Profesión *', hint: 'Ej. Ingeniero en Sistemas (solo letras, 2-100)'),
                        _field('empresa', 'Empresa o Lugar de Trabajo *', hint: 'Ej. Soluciones Digitales S.A. (2-100 caracteres)'),
                        _field('ingresoMensual', 'Ingreso mensual estimado (\$ MXN) *', hint: 'Ej. 18500.00 (solo números, máx. 2 decimales)', keyboardType: const TextInputType.numberWithOptions(decimal: true)),
                      ]),
                      _section('5. Credenciales de Seguridad', [
                        _field('password', 'Contraseña de acceso *', hint: '8-64 caracteres con mayúscula, minúscula, número y símbolo', obscure: true),
                        _field('passwordConfirmacion', 'Confirmar contraseña *', hint: 'Repite exactamente la misma contraseña', obscure: true),
                        PasswordRequirementsList(
                          password: _fields['password']!.text,
                          confirmation: _fields['passwordConfirmacion']!.text,
                        ),
                      ]),
                      const SizedBox(height: 8),
                      Material(
                        color: const Color(0xFFF8FAFC),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          children: [
                            CheckboxListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                              value: _acceptedPrivacy,
                              activeColor: primaryNavy,
                              onChanged: _loading
                                  ? null
                                  : (value) => setState(() => _acceptedPrivacy = value ?? false),
                              title: const Text(
                                'He leído y acepto los Términos, Condiciones de Apertura y el Aviso de Privacidad Institucional.',
                                style: TextStyle(color: textDark, fontSize: 13, fontWeight: FontWeight.w600),
                              ),
                              controlAffinity: ListTileControlAffinity.leading,
                            ),
                            Padding(
                              padding: const EdgeInsets.only(left: 48, bottom: 10, right: 12),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton.icon(
                                  style: TextButton.styleFrom(
                                    foregroundColor: accentBlue,
                                    padding: EdgeInsets.zero,
                                  ),
                                  onPressed: _showTermsAndConditions,
                                  icon: const Icon(Icons.description_outlined, size: 18),
                                  label: const Text(
                                    'Consultar términos y condiciones legales completos',
                                    style: TextStyle(fontSize: 12, decoration: TextDecoration.underline),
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
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: goldAccent,
                          foregroundColor: textDark,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: _loading ? null : _submit,
                        child: _loading
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(strokeWidth: 2, color: textDark),
                              )
                            : const Text(
                                'Crear cuenta',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, letterSpacing: 0.5),
                              ),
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
            style: const TextStyle(color: Color(0xFF8F1D14), fontWeight: FontWeight.w500),
          ),
        ),
      ],
    ),
  );
}

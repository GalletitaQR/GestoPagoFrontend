import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:qr_flutter/qr_flutter.dart';

import 'registration_page.dart';
import 'theme.dart';

const Duration kSessionInactivityTimeout = Duration(minutes: 3);

String get _configuredApiUrl {
  const configuredUrl = String.fromEnvironment('API_BASE_URL');
  if (configuredUrl.isNotEmpty) return configuredUrl;
  return kIsWeb ? 'http://localhost:8080' : 'http://10.0.2.2:8080';
}

void main() {
  runApp(const GestoPagoPwa());
}

class GestoPagoPwa extends StatelessWidget {
  const GestoPagoPwa({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PuntoListo - Pagos y Recargas al Instante',
      debugShowCheckedModeBanner: false,
      initialRoute: '/login',
      onGenerateRoute: (settings) {
        if (settings.name == '/register') {
          final apiUrl = settings.arguments as String? ?? _configuredApiUrl;
          return MaterialPageRoute<String>(
            settings: const RouteSettings(name: '/register'),
            builder: (_) => RegistrationPage(
              apiUrl: apiUrl,
              register: (payload) =>
                  ApiService(apiUrl).registerCustomer(payload),
              checkCurpAvailability: (curp) =>
                  ApiService(apiUrl).checkCustomerCurpAvailability(curp),
              checkEmailAvailability: (email) =>
                  ApiService(apiUrl).checkCustomerEmailAvailability(email),
            ),
          );
        }
        return MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/login'),
          builder: (_) => const AccessPage(),
        );
      },
      theme: buildGestoPagoTheme(),
    );
  }
}

class AccessPage extends StatefulWidget {
  const AccessPage({this.initialEmail, super.key});

  final String? initialEmail;

  @override
  State<AccessPage> createState() => _AccessPageState();
}

class _AccessPageState extends State<AccessPage> with WidgetsBindingObserver {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  bool _loading = false;
  bool _showPassword = false;
  bool _needsCode = false;
  bool _setupRequired = false;
  bool _sessionReplacementRequired = false;
  String? _challengeId;
  String? _provisioningUri;
  String? _token;
  String? _error;
  String? _notice;
  Map<String, dynamic>? _loginUserData;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _email.text = widget.initialEmail ?? '';
    if (kIsWeb) {
      final path = Uri.base.path;
      if (path != '/login' && path != '/register') {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          SystemNavigator.routeInformationUpdated(
            uri: Uri(path: '/login'),
            replace: true,
          );
        });
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _email.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  @override
  Future<bool> didPushRouteInformation(
    RouteInformation routeInformation,
  ) async {
    final path = routeInformation.uri.path;
    if (_token != null && (path == '/login' || path == '/' || path.isEmpty)) {
      await _signOut(notice: 'Sesión cerrada al regresar al inicio de sesión.');
      return true;
    }
    if (_token == null && path != '/login' && path != '/register') {
      if (kIsWeb) {
        SystemNavigator.routeInformationUpdated(
          uri: Uri(path: '/login'),
          replace: true,
        );
      }
      return true;
    }
    return false;
  }

  ApiService get _api => ApiService(_configuredApiUrl);

  String? _validateApiUrl(String? value) {
    final uri = Uri.tryParse(value?.trim() ?? '');
    if (uri == null ||
        !uri.hasAuthority ||
        uri.userInfo.isNotEmpty ||
        uri.path.isNotEmpty && uri.path != '/' ||
        uri.hasQuery ||
        uri.hasFragment) {
      return 'Escribe solo el origen del backend, por ejemplo http://servidor:8080 o https://api.ejemplo.com.';
    }
    if (uri.scheme != 'http' && uri.scheme != 'https') {
      return 'El esquema del backend debe ser HTTP o HTTPS.';
    }
    if (kIsWeb && Uri.base.scheme == 'https' && uri.scheme == 'http') {
      return 'El navegador bloquea peticiones HTTP desde un sitio HTTPS (Mixed Content). Usa HTTPS para el backend.';
    }
    return null;
  }

  Future<void> _signIn() async {
    final apiUrlError = _validateApiUrl(_configuredApiUrl);
    if (apiUrlError != null) {
      setState(() => _error = apiUrlError);
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    await _run(() async {
      final result = await _api.login(_email.text.trim(), _password.text);
      setState(() {
        _challengeId = result['challengeId'] as String?;
        _setupRequired = result['configuracion2faRequerida'] == true;
        _provisioningUri = result['provisioningUri'] as String?;
        _needsCode = result['requiere2fa'] == true;
        _sessionReplacementRequired = false;
        _notice = null;
        _error = _needsCode
            ? null
            : 'El backend no devolvió el reto 2FA esperado.';
      });
    });
  }

  Future<void> _openRegistration() async {
    final apiUrlError = _validateApiUrl(_configuredApiUrl);
    if (apiUrlError != null) {
      setState(() {
        _error = apiUrlError;
        _notice = null;
      });
      return;
    }
    final apiUrl = _configuredApiUrl;
    final registeredEmail = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => RegistrationPage(
          apiUrl: apiUrl,
          register: (payload) => ApiService(apiUrl).registerCustomer(payload),
          checkCurpAvailability: (curp) =>
              ApiService(apiUrl).checkCustomerCurpAvailability(curp),
          checkEmailAvailability: (email) =>
              ApiService(apiUrl).checkCustomerEmailAvailability(email),
        ),
      ),
    );
    if (registeredEmail != null && mounted) {
      setState(() {
        _email.text = registeredEmail;
        _notice = 'Cuenta creada exitosamente. Inicia sesión para vincular tu Google Authenticator.';
        _error = null;
      });
    }
  }

  Future<void> _verifyCode() async {
    if (_challengeId == null || _code.text.trim().length != 6) {
      setState(
        () => _error =
            'Escribe el código de seis dígitos de Google Authenticator.',
      );
      return;
    }
    await _run(() async {
      final result = await _api.verifyTwoFactor(
        _challengeId!,
        _code.text.trim(),
      );
      if (result['requiereConfirmacionSesion'] == true) {
        setState(() {
          _sessionReplacementRequired = true;
          _error = null;
        });
        return;
      }
      _completeLogin(result);
    });
  }

  Future<void> _replaceActiveSession() async {
    final challengeId = _challengeId;
    if (challengeId == null) return;
    await _run(() async {
      final result = await _api.replaceSession(challengeId);
      _completeLogin(result);
    });
  }

  void _completeLogin(Map<String, dynamic> result) {
    final token = result['token'] as String?;
    if (token == null || token.isEmpty) {
      throw const ApiException(
        'La verificación no devolvió un token de acceso.',
      );
    }
    setState(() {
      _token = token;
      _loginUserData = result;
      _needsCode = false;
      _challengeId = null;
      _provisioningUri = null;
      _sessionReplacementRequired = false;
      _password.clear();
      _code.clear();
      _error = null;
    });
  }

  Future<void> _signOut({String? notice}) async {
    final token = _token;
    if (token != null) {
      try {
        await _api.logout(token);
      } catch (_) {}
    }
    if (kIsWeb) {
      SystemNavigator.routeInformationUpdated(
        uri: Uri(path: '/login'),
        replace: true,
      );
    }
    if (!mounted) return;
    setState(() {
      _token = null;
      _loginUserData = null;
      _needsCode = false;
      _challengeId = null;
      _provisioningUri = null;
      _sessionReplacementRequired = false;
      _error = null;
      _notice = notice;
    });
  }

  Future<void> _openForgotPassword() async {
    await showDialog<void>(
      context: context,
      builder: (context) =>
          _ForgotPasswordDialog(api: _api, initialEmail: _email.text.trim()),
    );
  }

  Future<void> _openRecover2fa() async {
    final recoveredChallenge = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) =>
          _Recover2faDialog(api: _api, initialEmail: _email.text.trim()),
    );
    if (recoveredChallenge != null && mounted) {
      setState(() {
        _challengeId = recoveredChallenge['challengeId'] as String?;
        _provisioningUri = recoveredChallenge['provisioningUri'] as String?;
        _setupRequired = true;
        _sessionReplacementRequired = false;
        _code.clear();
        _notice = 'Segundo factor restablecido. Escanea el nuevo código QR con Google Authenticator.';
        _error = null;
      });
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await action();
    } on ApiException catch (exception) {
      setState(() => _error = exception.message);
    } catch (_) {
      setState(
        () => _error = 'No fue posible conectar con el backend. Verifica que el servidor esté activo.',
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_token != null) {
      return DashboardPage(
        api: _api,
        token: _token!,
        userEmail: _email.text.trim(),
        loginData: _loginUserData ?? {},
        onLogout: () => _signOut(),
        onSessionExpired: (reason) => _signOut(notice: reason),
        onAccountCancelled: () => _signOut(
          notice: 'Tu cuenta fue cancelada exitosamente conforme a tus derechos ARCO.',
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: const [
            PuntoListoLogo(size: 32, borderRadius: 8),
            SizedBox(width: 10),
            Flexible(
              child: Text('PuntoListo', overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        actions: [
          if (MediaQuery.sizeOf(context).width >= 430)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'PAGOS Y RECARGAS',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 900;
            final isCompact = constraints.maxWidth < 440;
            final authCard = ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Card(
                child: Padding(
                  padding: EdgeInsets.all(isCompact ? 22 : 32),
                  child: _needsCode ? _twoFactorForm() : _loginForm(),
                ),
              ),
            );

            if (!isWide) {
              return Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(isCompact ? 16 : 20),
                  child: authCard,
                ),
              );
            }

            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 36,
                  vertical: 24,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1040),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        flex: 5,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 40,
                            vertical: 52,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(28),
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [kBrandNavy, Color(0xFF13507A)],
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const PuntoListoLogo(size: 72, borderRadius: 18),
                              const SizedBox(height: 28),
                              const Text(
                                'PuntoListo',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 32,
                                  fontWeight: FontWeight.w800,
                                  height: 1.15,
                                  letterSpacing: -0.6,
                                ),
                              ),
                              const SizedBox(height: 12),
                              const Text(
                                'Pagos y recargas al instante en una sola plataforma.',
                                style: TextStyle(
                                  color: Color(0xFFD2E3EF),
                                  fontSize: 15,
                                  height: 1.5,
                                ),
                              ),
                              const SizedBox(height: 36),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.lock_outline_rounded,
                                      color: kGoldButton,
                                      size: 15,
                                    ),
                                    SizedBox(width: 8),
                                    Text(
                                      'Conexión protegida · 2FA',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 36),
                      Expanded(flex: 5, child: Center(child: authCard)),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _loginForm() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: PuntoListoLogo(size: 64, borderRadius: 16)),
          const SizedBox(height: 16),
          Text(
            'Bienvenido',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 6),
          const Text(
            'Ingresa con tus credenciales bancarias para acceder al catálogo y compras.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF68788A), fontSize: 13),
          ),
          const SizedBox(height: 24),
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.username],
            maxLength: 100,
            inputFormatters: [
              FilteringTextInputFormatter.deny(RegExp(r'\s')),
              LengthLimitingTextInputFormatter(100),
            ],
            decoration: const InputDecoration(
              labelText: 'Correo electrónico',
              hintText: 'Ej. usuario@correo.com',
              counterText: '',
              prefixIcon: Icon(Icons.email_outlined, color: kBrandNavy),
            ),
            validator: (value) => value != null && value.contains('@')
                ? null
                : 'Escribe un correo electrónico válido.',
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _password,
            obscureText: !_showPassword,
            maxLength: 64,
            inputFormatters: [LengthLimitingTextInputFormatter(64)],
            autofillHints: const [AutofillHints.password],
            decoration: InputDecoration(
              labelText: 'Contraseña',
              hintText: 'Ingresa tu contraseña de acceso',
              counterText: '',
              prefixIcon: const Icon(Icons.lock_outline, color: kBrandNavy),
              suffixIcon: IconButton(
                onPressed: () => setState(() => _showPassword = !_showPassword),
                icon: Icon(
                  _showPassword ? Icons.visibility_off : Icons.visibility,
                  color: kBrandNavy,
                ),
                tooltip: _showPassword ? 'Ocultar' : 'Mostrar',
              ),
            ),
            // En login: SOLO validar que no esté vacía (no complejidad al ingresar)
            validator: (value) => value != null && value.isNotEmpty
                ? null
                : 'La contraseña es obligatoria.',
            onFieldSubmitted: (_) => _signIn(),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _loading ? null : _openForgotPassword,
              style: TextButton.styleFrom(
                foregroundColor: kAccentBlue,
                padding: const EdgeInsets.symmetric(vertical: 4),
              ),
              child: const Text('¿Olvidaste tu contraseña?'),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            _ErrorBanner(message: _error!),
          ],
          if (_notice != null) ...[
            const SizedBox(height: 12),
            _NoticeBanner(message: _notice!),
          ],
          const SizedBox(height: 18),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: kGoldButton,
              foregroundColor: kTextDark,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: _loading ? null : _signIn,
            child: _loading
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: kTextDark,
                    ),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Text(
                        'Continuar',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      SizedBox(width: 8),
                      Icon(Icons.arrow_forward_rounded, size: 20),
                    ],
                  ),
          ),
          const SizedBox(height: 20),
          const Divider(),
          const SizedBox(height: 8),
          const Text(
            '¿Aún no tienes una cuenta bancaria?',
            textAlign: TextAlign.center,
          ),
          TextButton(
            onPressed: _loading ? null : _openRegistration,
            style: TextButton.styleFrom(foregroundColor: kBrandNavy),
            child: const Text(
              'Crear una cuenta nueva',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _twoFactorForm() {
    if (_sessionReplacementRequired) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.devices_outlined, size: 48, color: kAccentBlue),
          const SizedBox(height: 16),
          Text(
            'Ya existe una sesión activa',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          const Text(
            'Si continúas, se cerrará la sesión del otro dispositivo antes de ingresar aquí.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF68788A)),
          ),
          if (_error != null) ...[
            const SizedBox(height: 16),
            _ErrorBanner(message: _error!),
          ],
          const SizedBox(height: 24),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: kBrandNavy,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: _loading ? null : _replaceActiveSession,
            child: Text(
              _loading
                  ? 'Cambiando sesión...'
                  : 'Cerrar sesión anterior e ingresar',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _loading
                ? null
                : () => setState(() {
                    _needsCode = false;
                    _sessionReplacementRequired = false;
                    _challengeId = null;
                    _code.clear();
                  }),
            style: TextButton.styleFrom(foregroundColor: kTextDark),
            child: const Text('Cancelar'),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Icon(Icons.verified_user_outlined, size: 48, color: kBrandNavy),
        const SizedBox(height: 16),
        Text(
          _setupRequired
              ? 'Configura tu segundo factor'
              : 'Verificación de seguridad 2FA',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        Text(
          _setupRequired
              ? 'Escanea este código con Google Authenticator y escribe el código de 6 dígitos generado.'
              : 'Escribe el código temporal de Google Authenticator para continuar.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xFF68788A)),
        ),
        if (_setupRequired && _provisioningUri != null) ...[
          const SizedBox(height: 20),
          Center(
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFDCE3EA)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x0A000000),
                    blurRadius: 8,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: QrImageView(
                data: _provisioningUri!,
                version: QrVersions.auto,
                size: 190,
              ),
            ),
          ),
        ],
        const SizedBox(height: 24),
        TextFormField(
          controller: _code,
          keyboardType: TextInputType.number,
          maxLength: 6,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(6),
          ],
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 22,
            letterSpacing: 8,
            fontWeight: FontWeight.bold,
            color: kBrandNavy,
          ),
          decoration: const InputDecoration(
            labelText: 'Código de 6 dígitos',
            hintText: 'Ej. 123456',
            counterText: '',
            prefixIcon: Icon(Icons.key, color: kBrandNavy),
          ),
          onFieldSubmitted: (_) => _verifyCode(),
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          _ErrorBanner(message: _error!),
        ],
        const SizedBox(height: 20),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: kGoldButton,
            foregroundColor: kTextDark,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: _loading ? null : _verifyCode,
          child: Text(
            _loading ? 'Verificando...' : 'Verificar e Ingresar',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: _loading
                  ? null
                  : () => setState(() => _needsCode = false),
              style: TextButton.styleFrom(foregroundColor: kTextDark),
              child: const Text('Volver al login'),
            ),
            TextButton(
              onPressed: _loading ? null : _openRecover2fa,
              style: TextButton.styleFrom(foregroundColor: kAccentBlue),
              child: const Text('¿Perdiste tu 2FA?'),
            ),
          ],
        ),
      ],
    );
  }
}

class DashboardPage extends StatefulWidget {
  const DashboardPage({
    required this.api,
    required this.token,
    required this.userEmail,
    required this.loginData,
    required this.onLogout,
    required this.onSessionExpired,
    this.onAccountCancelled,
    super.key,
  });

  final ApiService api;
  final String token;
  final String userEmail;
  final Map<String, dynamic> loginData;
  final VoidCallback onLogout;
  final void Function(String reason) onSessionExpired;
  final VoidCallback? onAccountCancelled;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  int _currentTabIndex = 0; // 0: Catálogo, 1: Compras, 2: Cuenta
  int _historyRefreshCounter = 0;
  int _profileRefreshCounter = 0;
  List<Map<String, dynamic>> _products = [];
  bool _loading = false;
  String? _error;
  String _searchQuery = '';
  String? _selectedCategory;

  Timer? _inactivityTimer;
  int _secondsRemaining = kSessionInactivityTimeout.inSeconds;
  bool _sessionExpiredTriggered = false;

  @override
  void initState() {
    super.initState();
    _startInactivityWatchdog();
    _loadProducts();
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncRoute(0));
  }

  @override
  void dispose() {
    _inactivityTimer?.cancel();
    super.dispose();
  }

  void _startInactivityWatchdog() {
    _inactivityTimer?.cancel();
    _secondsRemaining = kSessionInactivityTimeout.inSeconds;
    _inactivityTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _sessionExpiredTriggered) return;
      if (_secondsRemaining <= 1) {
        _handleSessionExpired(
          'Tu sesión se cerró automáticamente tras 3 minutos de inactividad por tu seguridad.',
        );
      } else {
        setState(() => _secondsRemaining--);
      }
    });
  }

  void _registerActivity() {
    if (_sessionExpiredTriggered) return;
    if (_secondsRemaining < kSessionInactivityTimeout.inSeconds) {
      setState(() => _secondsRemaining = kSessionInactivityTimeout.inSeconds);
    }
  }

  void _handleSessionExpired(String reason) {
    if (_sessionExpiredTriggered) return;
    _sessionExpiredTriggered = true;
    _inactivityTimer?.cancel();
    widget.onSessionExpired(reason);
  }

  void _checkUnauthorized(Object error) {
    if (error is ApiException && error.statusCode == 401) {
      _handleSessionExpired(
        'Tu sesión expiró por inactividad o se abrió en otro dispositivo.',
      );
    }
  }

  String get _formattedRemainingTime {
    final minutes = (_secondsRemaining ~/ 60).toString().padLeft(2, '0');
    final seconds = (_secondsRemaining % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  String get _currentRouteName => switch (_currentTabIndex) {
    0 => '/catalogo',
    1 => '/compras',
    2 => '/perfil',
    _ => '/catalogo',
  };

  void _syncRoute(int index) {
    _registerActivity();
    setState(() {
      _currentTabIndex = index;
      if (index == 1) {
        _historyRefreshCounter++;
      } else if (index == 2) {
        _profileRefreshCounter++;
      }
    });
    final routeName = switch (index) {
      0 => '/catalogo',
      1 => '/compras',
      2 => '/perfil',
      _ => '/catalogo',
    };
    if (kIsWeb) {
      try {
        SystemNavigator.routeInformationUpdated(
          uri: Uri(path: routeName),
          replace: true,
        );
      } catch (_) {}
    }
  }

  Future<void> _loadProducts() async {
    _registerActivity();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final products = await widget.api.products(widget.token);
      if (mounted) setState(() => _products = products);
    } catch (e) {
      _checkUnauthorized(e);
      if (mounted)
        setState(() => _error = 'No fue posible cargar el catálogo: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _syncProductsWithProvider() async {
    _registerActivity();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sincronizar Catálogo'),
        content: const Text(
          'Se consultarán los servicios de GestoPago y se actualizará el catálogo en la base de datos.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sincronizar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _loading = true);
    try {
      final res = await widget.api.syncProducts(widget.token);
      await _loadProducts();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              res['mensaje'] ?? 'Catálogo sincronizado exitosamente.',
            ),
          ),
        );
      }
    } catch (e) {
      _checkUnauthorized(e);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al sincronizar: $e'),
            backgroundColor: kErrorFg,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _buyProduct(Map<String, dynamic> product) async {
    _registerActivity();
    final success = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _PurchaseDialog(
        api: widget.api,
        token: widget.token,
        product: product,
        onActivity: _registerActivity,
        onUnauthorized: () => _handleSessionExpired(
          'Tu sesión expiró por inactividad o se abrió en otro dispositivo.',
        ),
      ),
    );
    if (success == true) {
      _syncRoute(1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWarningWindow = _secondsRemaining <= 30;
    final bodyStack = IndexedStack(
      index: _currentTabIndex,
      children: [
        _buildCatalogView(),
        _HistoryView(
          api: widget.api,
          token: widget.token,
          products: _products,
          refreshSignal: _historyRefreshCounter,
          onUnauthorized: () => _handleSessionExpired(
            'Tu sesión expiró por inactividad o se abrió en otro dispositivo.',
          ),
        ),
        _CustomerAccountView(
          api: widget.api,
          token: widget.token,
          userEmail: widget.userEmail,
          refreshSignal: _profileRefreshCounter,
          onUnauthorized: () => _handleSessionExpired(
            'Tu sesión expiró por inactividad o se abrió en otro dispositivo.',
          ),
          onAccountCancelled: widget.onAccountCancelled ?? widget.onLogout,
        ),
      ],
    );

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _registerActivity(),
      onPointerMove: (_) => _registerActivity(),
      onPointerHover: (_) => _registerActivity(),
      onPointerSignal: (_) => _registerActivity(),
      child: NotificationListener<ScrollNotification>(
        onNotification: (_) {
          _registerActivity();
          return false;
        },
        child: Focus(
          autofocus: false,
          onKeyEvent: (_, _) {
            _registerActivity();
            return KeyEventResult.ignored;
          },
          child: LayoutBuilder(
            builder: (context, constraints) {
              final useRail = constraints.maxWidth >= 840;
              final extendRail = constraints.maxWidth >= 1120;

              return Scaffold(
                appBar: AppBar(
                  title: Row(
                    children: [
                      const PuntoListoLogo(size: 34, borderRadius: 9),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'PuntoListo',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 17,
                              ),
                            ),
                            Text(
                              'Ruta: $_currentRouteName',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: kGoldButton,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  actions: [
                    Tooltip(
                      message:
                          'La sesión se cierra tras 3 minutos sin actividad',
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: isWarningWindow
                              ? kGoldButton
                              : Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.timer_outlined,
                              size: 15,
                              color: isWarningWindow ? kTextDark : kGoldButton,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              _formattedRemainingTime,
                              style: TextStyle(
                                color: isWarningWindow
                                    ? kTextDark
                                    : Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (constraints.maxWidth >= 600)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Chip(
                          backgroundColor: const Color(0xFF134C73),
                          side: BorderSide.none,
                          label: Text(
                            widget.userEmail,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          avatar: const Icon(
                            Icons.person,
                            color: kGoldButton,
                            size: 16,
                          ),
                        ),
                      ),
                    IconButton(
                      icon: const Icon(Icons.logout_rounded),
                      tooltip: 'Cerrar sesión',
                      onPressed: widget.onLogout,
                    ),
                    const SizedBox(width: 8),
                  ],
                ),
                bottomNavigationBar: useRail
                    ? null
                    : NavigationBar(
                        selectedIndex: _currentTabIndex,
                        onDestinationSelected: _syncRoute,
                        destinations: const [
                          NavigationDestination(
                            icon: Icon(Icons.storefront_outlined),
                            selectedIcon: Icon(Icons.storefront_rounded),
                            label: 'Catálogo',
                          ),
                          NavigationDestination(
                            icon: Icon(Icons.receipt_long_outlined),
                            selectedIcon: Icon(Icons.receipt_long_rounded),
                            label: 'Mis Compras',
                          ),
                          NavigationDestination(
                            icon: Icon(Icons.manage_accounts_outlined),
                            selectedIcon: Icon(Icons.manage_accounts_rounded),
                            label: 'Cuenta',
                          ),
                        ],
                      ),
                body: useRail
                    ? Row(
                        children: [
                          NavigationRail(
                            extended: extendRail,
                            selectedIndex: _currentTabIndex,
                            onDestinationSelected: _syncRoute,
                            leading: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: extendRail
                                  ? const Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 16,
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.shield_rounded,
                                            color: kAccentBlue,
                                            size: 18,
                                          ),
                                          SizedBox(width: 8),
                                          Text(
                                            'MENÚ PRINCIPAL',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                              color: kTextMuted,
                                              letterSpacing: 0.8,
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  : const Icon(
                                      Icons.shield_rounded,
                                      color: kAccentBlue,
                                      size: 22,
                                    ),
                            ),
                            destinations: const [
                              NavigationRailDestination(
                                icon: Icon(Icons.storefront_outlined),
                                selectedIcon: Icon(Icons.storefront_rounded),
                                label: Text('Catálogo'),
                              ),
                              NavigationRailDestination(
                                icon: Icon(Icons.receipt_long_outlined),
                                selectedIcon: Icon(Icons.receipt_long_rounded),
                                label: Text('Mis Compras'),
                              ),
                              NavigationRailDestination(
                                icon: Icon(Icons.manage_accounts_outlined),
                                selectedIcon: Icon(
                                  Icons.manage_accounts_rounded,
                                ),
                                label: Text('Cuenta de Cliente'),
                              ),
                            ],
                          ),
                          const VerticalDivider(width: 1, thickness: 1),
                          Expanded(child: bodyStack),
                        ],
                      )
                    : bodyStack,
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildCatalogView() {
    if (_loading && _products.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: kBrandNavy));
    }

    final categories = <String>{};
    for (final p in _products) {
      final cat = (p['servicio'] ?? p['categoria'] ?? '').toString().trim();
      if (cat.isNotEmpty) categories.add(cat);
    }
    final sortedCategories = categories.toList()..sort();

    final filtered = _products.where((p) {
      final name = (p['nombre'] ?? p['producto'] ?? '')
          .toString()
          .toLowerCase();
      final cat = (p['servicio'] ?? p['categoria'] ?? '').toString();
      final matchesQuery =
          _searchQuery.isEmpty ||
          name.contains(_searchQuery.toLowerCase()) ||
          cat.toLowerCase().contains(_searchQuery.toLowerCase());
      final matchesCategory =
          _selectedCategory == null || cat == _selectedCategory;
      return matchesQuery && matchesCategory;
    }).toList();

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(bottom: BorderSide(color: kBorderSubtle)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Catálogo de Productos y Servicios',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Chip(
                    backgroundColor: kSurfaceSoft,
                    label: Text(
                      '${filtered.length} disponibles',
                      style: const TextStyle(
                        color: kBrandNavy,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final searchField = TextField(
                    decoration: const InputDecoration(
                      hintText:
                          'Buscar recarga o servicio (ej. Telcel, CFE)...',
                      prefixIcon: Icon(Icons.search, color: kBrandNavy),
                      isDense: true,
                    ),
                    onChanged: (val) =>
                        setState(() => _searchQuery = val.trim()),
                  );
                  final syncButton = FilledButton.icon(
                    onPressed: _syncProductsWithProvider,
                    icon: const Icon(Icons.sync, size: 18),
                    label: const Text('Sincronizar'),
                  );

                  if (constraints.maxWidth < 460) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        searchField,
                        const SizedBox(height: 10),
                        syncButton,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: searchField),
                      const SizedBox(width: 12),
                      syncButton,
                    ],
                  );
                },
              ),
              if (sortedCategories.isNotEmpty) ...[
                const SizedBox(height: 10),
                SizedBox(
                  height: 38,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      ChoiceChip(
                        label: const Text('Todos'),
                        selected: _selectedCategory == null,
                        selectedColor: kAccentBlue.withValues(alpha: 0.2),
                        onSelected: (_) =>
                            setState(() => _selectedCategory = null),
                      ),
                      const SizedBox(width: 8),
                      ...sortedCategories.map(
                        (c) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(c),
                            selected: _selectedCategory == c,
                            selectedColor: kAccentBlue.withValues(alpha: 0.2),
                            onSelected: (sel) => setState(
                              () => _selectedCategory = sel ? c : null,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),

        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: _ErrorBanner(message: _error!),
          ),

        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.search_off_rounded,
                        size: 60,
                        color: Color(0xFF68788A),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _products.isEmpty
                            ? 'No hay productos disponibles.'
                            : 'No se encontraron coincidencias.',
                        style: const TextStyle(
                          fontSize: 16,
                          color: Color(0xFF68788A),
                        ),
                      ),
                      if (_products.isEmpty) ...[
                        const SizedBox(height: 12),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: kBrandNavy,
                          ),
                          onPressed: _loadProducts,
                          child: const Text('Recargar Catálogo'),
                        ),
                      ],
                    ],
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth;
                    final crossAxisCount = width > 1100
                        ? 4
                        : (width > 750 ? 3 : (width > 480 ? 2 : 1));
                    final cardExtent = crossAxisCount == 1 ? 215.0 : 240.0;
                    return GridView.builder(
                      padding: EdgeInsets.all(width < 460 ? 14 : 20),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: crossAxisCount,
                        crossAxisSpacing: 14,
                        mainAxisSpacing: 14,
                        mainAxisExtent: cardExtent,
                      ),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final product = filtered[index];
                        return _ProductCard(
                          product: product,
                          onBuy: () => _buyProduct(product),
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product, required this.onBuy});

  final Map<String, dynamic> product;
  final VoidCallback onBuy;

  IconData _iconForProduct(String name, String category, bool isService) {
    final text = '$name $category'.toLowerCase();
    if (text.contains('cfe') ||
        text.contains('luz') ||
        text.contains('energ')) {
      return Icons.electrical_services_rounded;
    }
    if (text.contains('agua')) return Icons.water_drop_rounded;
    if (text.contains('telcel') ||
        text.contains('movistar') ||
        text.contains('at&t') ||
        text.contains('unefon') ||
        !isService) {
      return Icons.smartphone_rounded;
    }
    if (text.contains('internet') ||
        text.contains('telmex') ||
        text.contains('izzi') ||
        text.contains('totalplay')) {
      return Icons.wifi_rounded;
    }
    if (text.contains('gas')) return Icons.local_fire_department_rounded;
    if (text.contains('cine') ||
        text.contains('spotify') ||
        text.contains('netflix') ||
        text.contains('amazon')) {
      return Icons.subscriptions_rounded;
    }
    return Icons.bolt_rounded;
  }

  void _showProductDetails(BuildContext context) {
    final name =
        (product['nombre'] ?? product['producto'] ?? 'Servicio GestoPago')
            .toString();
    final category = (product['servicio'] ?? product['categoria'] ?? 'General')
        .toString();
    final description =
        (product['descripcion'] ??
                product['legend'] ??
                'Producto disponible para operación inmediata.')
            .toString();
    final price = product['precio'];
    final code = product['codigoProducto'] ?? product['idProducto'] ?? 'N/D';
    final serviceId = product['idServicio'] ?? 'N/D';
    final isService = int.tryParse('${product['tipoFront']}') == 2;

    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFE8F1F5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                _iconForProduct(name, category, isService),
                color: kBrandNavy,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                name,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 17,
                  color: kBrandNavy,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                Chip(
                  label: Text(category, style: const TextStyle(fontSize: 12)),
                ),
                Chip(
                  backgroundColor: const Color(0xFFEDFBF5),
                  label: Text(
                    isService ? 'Pago de servicio' : 'Recarga / Pin',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF0F766E),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              description,
              style: const TextStyle(
                fontSize: 13,
                height: 1.4,
                color: kTextDark,
              ),
            ),
            const Divider(height: 24),
            Text(
              'Código Producto: $code  |  ID Servicio: $serviceId',
              style: const TextStyle(fontSize: 12, color: Color(0xFF68788A)),
            ),
            const SizedBox(height: 8),
            Text(
              price != null
                  ? 'Precio: \$${price.toString()} MXN'
                  : 'Monto variable definido por el usuario',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: kBrandNavy,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: kGoldButton,
              foregroundColor: kTextDark,
            ),
            onPressed: () {
              Navigator.pop(context);
              onBuy();
            },
            icon: const Icon(Icons.shopping_cart_checkout_rounded, size: 18),
            label: const Text(
              'Comprar ahora',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final name =
        (product['nombre'] ?? product['producto'] ?? 'Servicio GestoPago')
            .toString();
    final category = (product['servicio'] ?? product['categoria'] ?? 'General')
        .toString();
    final description = (product['descripcion'] ?? product['legend'] ?? '')
        .toString();
    final price = product['precio'];
    final formattedPrice = price == null ? null : '\$${price.toString()} MXN';
    final isService = int.tryParse('${product['tipoFront']}') == 2;

    return Card(
      elevation: 2,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE5EAF0)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _showProductDetails(context),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE8F1F5),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      _iconForProduct(name, category, isService),
                      color: kAccentBlue,
                      size: 22,
                    ),
                  ),
                  const Spacer(),
                  if (formattedPrice != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: kGoldButton.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: kGoldButton),
                      ),
                      child: Text(
                        formattedPrice,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: kTextDark,
                          fontSize: 13,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: kBrandNavy,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                category,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: kAccentBlue,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
              if (description.isNotEmpty) ...[
                const SizedBox(height: 8),
                Expanded(
                  child: Text(
                    description,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF68788A),
                      fontSize: 12,
                      height: 1.3,
                    ),
                  ),
                ),
              ] else
                const Spacer(),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: kGoldButton,
                    foregroundColor: kTextDark,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: onBuy,
                  icon: const Icon(
                    Icons.shopping_cart_checkout_rounded,
                    size: 18,
                  ),
                  label: const Text(
                    'Comprar',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PurchaseDialog extends StatefulWidget {
  const _PurchaseDialog({
    required this.api,
    required this.token,
    required this.product,
    required this.onActivity,
    required this.onUnauthorized,
  });

  final ApiService api;
  final String token;
  final Map<String, dynamic> product;
  final VoidCallback onActivity;
  final VoidCallback onUnauthorized;

  @override
  State<_PurchaseDialog> createState() => _PurchaseDialogState();
}

class _PurchaseDialogState extends State<_PurchaseDialog> {
  final _phone = TextEditingController();
  final _reference = TextEditingController();
  final _amount = TextEditingController();
  final _pin = TextEditingController();

  bool _pinRequested = false;
  bool _loading = false;
  String? _error;
  String? _resultMessage;
  String? _outcomeType;
  late final String _purchaseUpc = _generatePurchaseUpc();

  bool get _isService => int.tryParse('${widget.product['tipoFront']}') == 2;
  String get _productName =>
      (widget.product['nombre'] ?? widget.product['producto'] ?? 'Producto')
          .toString();
  double? get _catalogPrice => double.tryParse('${widget.product['precio']}');
  int? get _productId => int.tryParse(
    '${widget.product['codigoProducto'] ?? widget.product['idProducto']}',
  );
  int? get _serviceId => int.tryParse('${widget.product['idServicio']}');

  @override
  void dispose() {
    _phone.dispose();
    _reference.dispose();
    _amount.dispose();
    _pin.dispose();
    super.dispose();
  }

  Future<void> _requestPin() async {
    if (_phone.text.trim().length != 10) {
      setState(
        () => _error = 'El teléfono destino debe tener exactamente 10 dígitos.',
      );
      return;
    }
    if (_isService &&
        (_reference.text.trim().isEmpty || _amount.text.trim().isEmpty)) {
      setState(
        () => _error = 'Ingresa la referencia del servicio y el monto a pagar.',
      );
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final amount = _isService
          ? double.tryParse(_amount.text.trim())
          : _catalogPrice;
      await widget.api.requestPurchasePin(
        widget.token,
        concept: _productName,
        amount: amount,
      );
      setState(() {
        _pinRequested = true;
        _error = null;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'PIN de autorización enviado a tu correo registrado.',
            ),
            backgroundColor: kBrandNavy,
          ),
        );
      }
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        if (mounted) Navigator.of(context).pop(false);
        widget.onUnauthorized();
        return;
      }
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _confirmPurchase() async {
    widget.onActivity();
    if (_pin.text.trim().length != 6) {
      setState(
        () =>
            _error = 'Ingresa el código PIN de 6 dígitos enviado a tu correo.',
      );
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _outcomeType = null;
    });
    try {
      final amount = _isService
          ? double.tryParse(_amount.text.trim())
          : _catalogPrice;
      // No se envía numeroCuenta ya que el backend lo determina automáticamente de la sesión
      final request = <String, dynamic>{
        'idProducto': _productId,
        'idServicio': _serviceId,
        'telefono': _phone.text.trim(),
        'pin': _pin.text.trim(),
        'upc': _purchaseUpc,
        if (_reference.text.trim().isNotEmpty)
          'referencia': _reference.text.trim(),
        'monto': ?amount,
      };

      final response = await widget.api.buyProduct(widget.token, request);
      setState(() {
        _outcomeType = 'EXITOSA';
        _resultMessage =
            'Compra confirmada exitosamente\n'
            'Folio / UPC: ${response['upc'] ?? 'Registrada'}\n'
            'Monto debitado: \$${response['montoDebitado'] ?? amount ?? '0.00'} MXN\n'
            'Nuevo saldo: \$${response['nuevoSaldo'] ?? 'Actualizado'} MXN';
      });
      await Future<void>.delayed(const Duration(milliseconds: 1600));
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        if (mounted) Navigator.of(context).pop(false);
        widget.onUnauthorized();
        return;
      }
      final msg = e.message;
      final lower = msg.toLowerCase();
      final details = e.details ?? const <String, dynamic>{};
      final legend =
          (details['leyenda'] ??
                  widget.product['descripcion'] ??
                  widget.product['legend'] ??
                  'Sin nota adicional para este producto.')
              .toString();
      final productName = (details['producto'] ?? _productName).toString();
      final rejectedUpc = (details['upc'] ?? _purchaseUpc).toString();
      setState(() {
        if (details.isNotEmpty ||
            lower.contains('rechaz') ||
            lower.contains('saldo insuficiente') ||
            lower.contains('carrier')) {
          _outcomeType = 'RECHAZADA';
        } else if (lower.contains('indeterminado') ||
            lower.contains('no se pudo confirmar') ||
            lower.contains('pendiente')) {
          _outcomeType = 'PENDIENTE';
        } else {
          _outcomeType = 'COMUNICACION';
        }
        _error =
            '$msg\n\nProducto: $productName\nNota del producto: $legend\nUPC: $rejectedUpc';
      });
    } catch (_) {
      setState(() {
        _outcomeType = 'COMUNICACION';
        _error =
            'Error de comunicación con el servidor. Verifica tu conexión antes de reintentar.'
            '\n\nProducto: $_productName'
            '\nNota del producto: ${_productLegend.isEmpty ? 'Sin nota adicional para este producto.' : _productLegend}'
            '\nUPC: $_purchaseUpc';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String get _productLegend =>
      (widget.product['descripcion'] ?? widget.product['legend'] ?? '')
          .toString()
          .trim();

  String _generatePurchaseUpc() {
    const characters = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';
    final random = Random.secure();
    return 'UPC${List.generate(12, (_) => characters[random.nextInt(characters.length)]).join()}';
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          const Icon(Icons.shopping_bag_outlined, color: kBrandNavy),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _productName,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
                color: kBrandNavy,
              ),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F1F5),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.account_balance_wallet,
                      color: kAccentBlue,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _catalogPrice != null
                            ? 'Precio a debitar: \$${_catalogPrice!.toStringAsFixed(2)} MXN'
                            : 'Pago de servicio con monto variable',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: kBrandNavy,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                maxLength: 10,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
                decoration: const InputDecoration(
                  labelText: 'Teléfono celular destino (10 dígitos) *',
                  hintText: 'Ej. 5512345678 (solo 10 dígitos numéricos)',
                  prefixIcon: Icon(Icons.phone_android, color: kBrandNavy),
                  counterText: '',
                ),
              ),
              if (_isService) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _reference,
                  maxLength: 100,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9-]')),
                    LengthLimitingTextInputFormatter(100),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Referencia / Contrato del servicio *',
                    hintText: 'Ej. 1234567890 (alfanumérico y guion, máx. 100)',
                    prefixIcon: Icon(Icons.receipt_outlined, color: kBrandNavy),
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _amount,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  maxLength: 11,
                  inputFormatters: [
                    DecimalInputFormatter(),
                    LengthLimitingTextInputFormatter(11),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Monto a pagar (\$ MXN) *',
                    hintText: 'Ej. 250.00 (mayor a cero, máx. 2 decimales)',
                    prefixIcon: Icon(Icons.attach_money, color: kBrandNavy),
                    counterText: '',
                  ),
                ),
              ],
              const SizedBox(height: 14),
              if (!_pinRequested) ...[
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: kBrandNavy,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: _loading ? null : _requestPin,
                  icon: const Icon(Icons.mail_outline, size: 20),
                  label: const Text('Solicitar PIN 2FA al Correo'),
                ),
              ] else ...[
                TextField(
                  controller: _pin,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 20,
                    letterSpacing: 6,
                    fontWeight: FontWeight.bold,
                    color: kBrandNavy,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'PIN de 6 dígitos recibido por correo',
                    hintText: 'Ej. 123456',
                    counterText: '',
                    prefixIcon: Icon(Icons.pin, color: kBrandNavy),
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: kGoldButton,
                    foregroundColor: kTextDark,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: _loading ? null : _confirmPurchase,
                  child: _loading
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: kTextDark,
                          ),
                        )
                      : const Text(
                          'Confirmar y Ejecutar Pago',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 14),
                _PurchaseOutcomeBanner(
                  outcomeType: _outcomeType ?? 'RECHAZADA',
                  message: _error!,
                ),
              ],
              if (_resultMessage != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEDFBF5),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF86E3CE)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.check_circle, color: Color(0xFF0F766E)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _resultMessage!,
                          style: const TextStyle(
                            color: Color(0xFF0F766E),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cerrar'),
        ),
      ],
    );
  }
}

class _HistoryView extends StatefulWidget {
  const _HistoryView({
    required this.api,
    required this.token,
    required this.products,
    required this.refreshSignal,
    required this.onUnauthorized,
  });

  final ApiService api;
  final String token;
  final List<Map<String, dynamic>> products;
  final int refreshSignal;
  final VoidCallback onUnauthorized;

  @override
  State<_HistoryView> createState() => _HistoryViewState();
}

class _HistoryViewState extends State<_HistoryView> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchHistory();
  }

  @override
  void didUpdateWidget(covariant _HistoryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshSignal != widget.refreshSignal) {
      _fetchHistory();
    }
  }

  Future<void> _fetchHistory() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await widget.api.history(widget.token);
      final successfulOnly = items
          .where(
            (item) =>
                (item['estatus'] ?? '').toString().toUpperCase() == 'EXITOSA',
          )
          .toList();
      if (mounted) setState(() => _items = successfulOnly);
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        widget.onUnauthorized();
        return;
      }
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted)
        setState(() => _error = e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _resolveProductName(Map<String, dynamic> item) {
    final direct = item['producto'] ?? item['concepto'];
    if (direct != null && direct.toString().trim().isNotEmpty) {
      return direct.toString();
    }
    final productId = item['idProducto']?.toString();
    if (productId != null) {
      for (final p in widget.products) {
        final code = (p['codigoProducto'] ?? p['idProducto'] ?? '').toString();
        if (code == productId) {
          return (p['nombre'] ?? p['producto'] ?? 'Producto #$productId')
              .toString();
        }
      }
      return 'Producto #$productId';
    }
    return 'Servicio GestoPago';
  }

  void _showTransactionDetail(Map<String, dynamic> item, String productName) {
    final folio = item['upc'] ?? item['folio'] ?? item['id'] ?? 'S/F';
    final monto = item['montoPago'] ?? item['monto'] ?? '0.00';
    final fecha = item['fechaCreacion'] ?? item['fecha'] ?? 'N/D';
    final telefono = item['telefono'] ?? 'N/D';
    final referencia = (item['referencia'] ?? '').toString();
    final cuenta = item['numeroCuenta'] ?? 'N/D';

    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: const [
            Icon(Icons.receipt_long_rounded, color: kBrandNavy),
            SizedBox(width: 10),
            Text(
              'Detalle de Compra',
              style: TextStyle(color: kBrandNavy, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _detailRow('Producto adquirido', productName),
              _detailRow('Importe', '\$$monto MXN'),
              _detailRow('Estatus', 'EXITOSA'),
              _detailRow('Referencia / UPC', folio.toString()),
              if (referencia.isNotEmpty)
                _detailRow('Referencia servicio', referencia),
              _detailRow('Teléfono destino', telefono.toString()),
              _detailRow('Cuenta cargada', cuenta.toString()),
              _detailRow('Fecha y hora', fecha.toString()),
            ],
          ),
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: kBrandNavy),
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 140,
          child: Text(
            label,
            style: const TextStyle(color: Color(0xFF68788A), fontSize: 13),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              color: kTextDark,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: kBrandNavy));
    }

    return RefreshIndicator(
      onRefresh: _fetchHistory,
      color: kBrandNavy,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.history_edu_rounded,
                  color: kBrandNavy,
                  size: 28,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Historial de Operaciones Exitosas',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const Text(
                        'Mostrando exclusivamente las transacciones confirmadas por GestoPago. Toca una compra para ver su detalle.',
                        style: TextStyle(
                          color: Color(0xFF68788A),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh, color: kBrandNavy),
                  onPressed: _fetchHistory,
                  tooltip: 'Actualizar',
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_items.isNotEmpty) ...[
              LayoutBuilder(
                builder: (context, constraints) {
                  final totalAmount = _items.fold<double>(0.0, (sum, item) {
                    final raw = item['montoPago'] ?? item['monto'];
                    return sum + (double.tryParse('${raw ?? 0}') ?? 0.0);
                  });
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      SizedBox(
                        width: constraints.maxWidth > 540
                            ? (constraints.maxWidth - 12) / 2
                            : constraints.maxWidth,
                        child: _KpiSummaryCard(
                          icon: Icons.check_circle_outline_rounded,
                          iconColor: kSuccessFg,
                          iconBg: kSuccessBg,
                          label: 'Compras Exitosas',
                          value: '${_items.length}',
                        ),
                      ),
                      SizedBox(
                        width: constraints.maxWidth > 540
                            ? (constraints.maxWidth - 12) / 2
                            : constraints.maxWidth,
                        child: _KpiSummaryCard(
                          icon: Icons.payments_outlined,
                          iconColor: kBrandNavy,
                          iconBg: kSurfaceSoft,
                          label: 'Monto Total Operado',
                          value: '\$${totalAmount.toStringAsFixed(2)} MXN',
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 20),
            ],
            if (_error != null) _ErrorBanner(message: _error!),
            if (_items.isEmpty)
              Container(
                padding: const EdgeInsets.all(40),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE5EAF0)),
                ),
                child: Column(
                  children: const [
                    Icon(
                      Icons.receipt_outlined,
                      size: 60,
                      color: Color(0xFF68788A),
                    ),
                    SizedBox(height: 12),
                    Text(
                      'Aún no registras transacciones de compra exitosas.',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: kTextDark,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Tus compras confirmadas aparecerán automáticamente aquí.',
                      style: TextStyle(color: Color(0xFF68788A), fontSize: 13),
                    ),
                  ],
                ),
              )
            else
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _items.length,
                itemBuilder: (context, index) {
                  final item = _items[index];
                  final folio =
                      item['upc'] ?? item['folio'] ?? item['id'] ?? 'S/F';
                  final producto = _resolveProductName(item);
                  final fecha = item['fechaCreacion'] ?? item['fecha'] ?? '';
                  final monto = item['montoPago'] ?? item['monto'];
                  final cuenta = item['numeroCuenta'] ?? '';

                  return Card(
                    elevation: 1,
                    margin: const EdgeInsets.only(bottom: 12),
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: Color(0xFFE5EAF0)),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _showTransactionDetail(item, producto),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEDFBF5),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.check_circle_rounded,
                                color: Color(0xFF0F766E),
                                size: 26,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    producto,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                      color: kBrandNavy,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Ref: $folio | Cuenta: $cuenta',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF68788A),
                                    ),
                                  ),
                                  if (fecha.toString().isNotEmpty)
                                    Text(
                                      'Fecha: $fecha',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Color(0xFF9AA8B7),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '\$${monto ?? '0.00'} MXN',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                    color: kTextDark,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE0F2FE),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text(
                                    'EXITOSA',
                                    style: TextStyle(
                                      color: Color(0xFF0369A1),
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _CustomerAccountView extends StatefulWidget {
  const _CustomerAccountView({
    required this.api,
    required this.token,
    required this.userEmail,
    required this.refreshSignal,
    required this.onUnauthorized,
    required this.onAccountCancelled,
  });

  final ApiService api;
  final String token;
  final String userEmail;
  final int refreshSignal;
  final VoidCallback onUnauthorized;
  final VoidCallback onAccountCancelled;

  @override
  State<_CustomerAccountView> createState() => _CustomerAccountViewState();
}

class _CustomerAccountViewState extends State<_CustomerAccountView> {
  Map<String, dynamic>? _clientData;
  Map<String, dynamic>? _accountData;
  bool _loading = false;
  bool _saving = false;
  String? _error;
  String? _success;

  final _phone = TextEditingController();
  final _altPhone = TextEditingController();
  final _calle = TextEditingController();
  final _numExt = TextEditingController();
  final _numInt = TextEditingController();
  final _colonia = TextEditingController();
  final _municipio = TextEditingController();
  final _cp = TextEditingController();
  final _ocupacion = TextEditingController();
  final _empresa = TextEditingController();
  final _ingreso = TextEditingController();

  String _selectedCountry = 'México';
  String? _selectedState;

  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void didUpdateWidget(covariant _CustomerAccountView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshSignal != widget.refreshSignal) {
      _loadProfile();
    }
  }

  @override
  void dispose() {
    _phone.dispose();
    _altPhone.dispose();
    _calle.dispose();
    _numExt.dispose();
    _numInt.dispose();
    _colonia.dispose();
    _municipio.dispose();
    _cp.dispose();
    _ocupacion.dispose();
    _empresa.dispose();
    _ingreso.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final client = await widget.api.getCustomer(
        widget.token,
        widget.userEmail,
      );
      Map<String, dynamic>? account;
      final numeroCuenta = client['numeroCuenta']?.toString();
      if (numeroCuenta != null && numeroCuenta.isNotEmpty) {
        try {
          account = await widget.api.getAccountByNumber(
            widget.token,
            numeroCuenta,
          );
        } catch (_) {}
      }
      if (account == null) {
        try {
          final accounts = await widget.api.getActiveAccounts(widget.token);
          final clientId = client['id'];
          for (final acc in accounts) {
            if (acc['clienteId'] == clientId) {
              account = acc;
              break;
            }
          }
        } catch (_) {}
      }

      setState(() {
        _clientData = client;
        _accountData = account;
        _phone.text = client['telefonoMovil'] ?? '';
        _altPhone.text = client['telefonoAlternativo'] ?? '';
        final dom = client['domicilio'] is Map
            ? client['domicilio'] as Map
            : {};
        _calle.text = dom['calle'] ?? '';
        _numExt.text = dom['numeroExterior'] ?? '';
        _numInt.text = dom['numeroInterior'] ?? '';
        _colonia.text = dom['colonia'] ?? '';
        _municipio.text = dom['municipio'] ?? '';
        final rawCountry = (dom['pais'] ?? 'México').toString().trim();
        _selectedCountry = kPaisesCatalogo.contains(rawCountry)
            ? rawCountry
            : 'México';
        final rawState = (dom['estado'] ?? '').toString().trim();
        _selectedState = rawState.isEmpty ? null : rawState;
        _cp.text = dom['codigoPostal'] ?? '';
        _ocupacion.text = client['ocupacion'] ?? '';
        _empresa.text = client['empresa'] ?? '';
        _ingreso.text = client['ingresoMensual']?.toString() ?? '';
      });
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        widget.onUnauthorized();
        return;
      }
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveChanges() async {
    if (!_formKey.currentState!.validate()) return;
    if (_clientData == null) return;

    setState(() {
      _saving = true;
      _error = null;
      _success = null;
    });

    try {
      final clientId = _clientData!['id'];

      // Actualización unificada con todos los campos permitidos y requeridos por ClienteActualizaRequest
      await widget.api.updateCustomer(widget.token, {
        'id': clientId,
        'bandera': 1,
        'nombre': _clientData!['nombre'],
        'segundoNombre': _clientData!['segundoNombre'],
        'apellidoPaterno': _clientData!['apellidoPaterno'],
        'apellidoMaterno': _clientData!['apellidoMaterno'],
        'fechaNacimiento': _clientData!['fechaNacimiento'],
        'sexo': _clientData!['sexo'],
        'nacionalidad': _clientData!['nacionalidad'],
        'estadoCivil': _clientData!['estadoCivil'],
        'correo': _clientData!['correo'],
        'telefonoMovil': _phone.text.trim(),
        'telefonoAlternativo': _altPhone.text.trim().isEmpty
            ? null
            : _altPhone.text.trim(),
        'domicilio': {
          'calle': _calle.text.trim(),
          'numeroExterior': _numExt.text.trim(),
          'numeroInterior': _numInt.text.trim().isEmpty
              ? null
              : _numInt.text.trim(),
          'colonia': _colonia.text.trim(),
          'municipio': _municipio.text.trim(),
          'estado': _selectedState ?? '',
          'codigoPostal': _cp.text.trim(),
          'pais': _selectedCountry,
        },
        'ocupacion': _ocupacion.text.trim(),
        'empresa': _empresa.text.trim(),
        'ingresoMensual': double.parse(_ingreso.text.trim()),
      });

      setState(() => _success = 'Información actualizada exitosamente.');
      await _loadProfile();
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        widget.onUnauthorized();
        return;
      }
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _cancelAccountArco() async {
    final clientId = int.tryParse('${_clientData?['id']}');
    if (clientId == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: kErrorFg),
            SizedBox(width: 10),
            Expanded(child: Text('Cancelar Cuenta (Derechos ARCO)')),
          ],
        ),
        content: const Text(
          'Conforme a tus derechos ARCO (Acceso, Rectificación, Cancelación y Oposición), '
          'al confirmar se dará de baja tu cuenta bancaria, se revocará tu acceso web y móvil '
          'y se suspenderá el tratamiento activo de tus datos personales.\n\n'
          '¿Deseas cancelar definitivamente tu cuenta?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Conservar cuenta'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: kErrorFg,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sí, cancelar mi cuenta'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.api.cancelCustomerAccount(widget.token, clientId);
      if (mounted) widget.onAccountCancelled();
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        widget.onUnauthorized();
        return;
      }
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: kBrandNavy));
    }

    final nombreCompleto =
        '${_clientData?['nombre'] ?? ''} ${_clientData?['apellidoPaterno'] ?? ''} ${_clientData?['apellidoMaterno'] ?? ''}'
            .trim();
    final numeroCuenta =
        _accountData?['numeroCuenta'] ??
        _clientData?['numeroCuenta'] ??
        '7420XXXXXXXXXX';
    final saldo = _accountData?['saldo'] ?? '0.00';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(26),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [kBrandNavy, Color(0xFF13507A)],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: kBrandNavy.withValues(alpha: 0.22),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.account_balance_wallet_rounded,
                            color: kGoldButton,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                nombreCompleto.isEmpty
                                    ? 'Cliente Bancario'
                                    : nombreCompleto,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 19,
                                  color: Colors.white,
                                ),
                              ),
                              Text(
                                widget.userEmail,
                                style: const TextStyle(
                                  color: Color(0xFFD2E3EF),
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: kGoldButton,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Text(
                            'ACTIVA',
                            style: TextStyle(
                              color: kTextDark,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    const Text(
                      'SALDO DISPONIBLE',
                      style: TextStyle(
                        color: Color(0xFFB3D0E4),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '\$$saldo MXN',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.credit_card_rounded,
                            color: kGoldButton,
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Cuenta vinculada: $numeroCuenta',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),
              Card(
                elevation: 1,
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: const [
                          Icon(
                            Icons.shield_outlined,
                            color: kBrandNavy,
                            size: 22,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Identificadores Oficiales Protegidos',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: kBrandNavy,
                              ),
                            ),
                          ),
                          Chip(
                            label: Text(
                              'Solo lectura',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF68788A),
                              ),
                            ),
                            backgroundColor: Color(0xFFF1F5F9),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Por normatividad financiera, la CURP, el RFC y el Número de Cuenta bancaria no pueden ser alterados tras su registro.',
                        style: TextStyle(
                          color: Color(0xFF68788A),
                          fontSize: 12,
                        ),
                      ),
                      const Divider(height: 24),
                      Row(
                        children: [
                          Expanded(
                            child: _readOnlyItem(
                              'CURP',
                              _clientData?['curp'] ?? 'Sin registrar',
                            ),
                          ),
                          Expanded(
                            child: _readOnlyItem(
                              'RFC',
                              _clientData?['rfc'] ?? 'Sin registrar',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _readOnlyItem(
                              'Fecha de Nacimiento',
                              _clientData?['fechaNacimiento'] ?? 'N/D',
                            ),
                          ),
                          Expanded(
                            child: _readOnlyItem(
                              'Sexo',
                              _clientData?['sexo'] ?? 'N/D',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 20),
              Card(
                elevation: 1,
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: const [
                            Icon(
                              Icons.edit_note_rounded,
                              color: kAccentBlue,
                              size: 24,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Editar Información de Contacto y Domicilio',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: kBrandNavy,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _phone,
                          keyboardType: TextInputType.phone,
                          maxLength: 10,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(10),
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Teléfono móvil (10 dígitos) *',
                            hintText: 'Ej. 5512345678 (solo 10 dígitos)',
                            counterText: '',
                          ),
                          validator: (v) =>
                              v != null && RegExp(r'^\d{10}$').hasMatch(v)
                              ? null
                              : 'Exactamente 10 dígitos numéricos.',
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _altPhone,
                          keyboardType: TextInputType.phone,
                          maxLength: 15,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(15),
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Teléfono alternativo (opcional)',
                            hintText: 'Ej. 4731234567 (7-15 dígitos)',
                            counterText: '',
                          ),
                          validator: (v) {
                            final trimmed = v?.trim() ?? '';
                            if (trimmed.isEmpty) return null;
                            return RegExp(r'^\d{7,15}$').hasMatch(trimmed)
                                ? null
                                : 'Entre 7 y 15 dígitos numéricos.';
                          },
                        ),
                        const SizedBox(height: 14),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final isCompact = constraints.maxWidth < 520;
                            final calleField = TextFormField(
                              controller: _calle,
                              maxLength: 100,
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'[a-zA-Z0-9áéíóúÁÉÍÓÚñÑüÜ\s.,#-]'),
                                ),
                                LengthLimitingTextInputFormatter(100),
                              ],
                              decoration: const InputDecoration(
                                labelText: 'Calle *',
                                hintText: 'Ej. Av. Juárez (2-100)',
                                counterText: '',
                              ),
                              validator: (v) =>
                                  v != null && v.trim().length >= 2
                                  ? null
                                  : 'Entre 2 y 100 caracteres.',
                            );
                            final numExtField = TextFormField(
                              controller: _numExt,
                              maxLength: 20,
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'[a-zA-Z0-9\s/-]'),
                                ),
                                LengthLimitingTextInputFormatter(20),
                              ],
                              decoration: const InputDecoration(
                                labelText: 'Núm. Ext *',
                                hintText: 'Ej. 124-A',
                                counterText: '',
                              ),
                              validator: (v) => v != null && v.trim().isNotEmpty
                                  ? null
                                  : 'Requerido.',
                            );
                            final numIntField = TextFormField(
                              controller: _numInt,
                              maxLength: 20,
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'[a-zA-Z0-9\s/-]'),
                                ),
                                LengthLimitingTextInputFormatter(20),
                              ],
                              decoration: const InputDecoration(
                                labelText: 'Núm. Int',
                                hintText: 'Ej. 4B',
                                counterText: '',
                              ),
                            );
                            final coloniaField = TextFormField(
                              controller: _colonia,
                              maxLength: 100,
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'[a-zA-Z0-9áéíóúÁÉÍÓÚñÑüÜ\s.,-]'),
                                ),
                                LengthLimitingTextInputFormatter(100),
                              ],
                              decoration: const InputDecoration(
                                labelText: 'Colonia *',
                                hintText: 'Ej. Centro (2-100)',
                                counterText: '',
                              ),
                              validator: (v) =>
                                  v != null && v.trim().length >= 2
                                  ? null
                                  : 'Entre 2 y 100 caracteres.',
                            );
                            final municipioField = TextFormField(
                              controller: _municipio,
                              maxLength: 100,
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'[a-zA-ZáéíóúÁÉÍÓÚñÑüÜ\s.-]'),
                                ),
                                LengthLimitingTextInputFormatter(100),
                              ],
                              decoration: const InputDecoration(
                                labelText: 'Municipio/Alcaldía *',
                                hintText: 'Ej. Guanajuato (solo letras)',
                                counterText: '',
                              ),
                              validator: (v) =>
                                  v != null &&
                                      v.trim().length >= 2 &&
                                      RegExp(r'^[a-zA-ZáéíóúÁÉÍÓÚñÑüÜ\s.-]+$')
                                          .hasMatch(v.trim())
                                  ? null
                                  : 'Solo letras y espacios.',
                            );
                            final countryField =
                                DropdownButtonFormField<String>(
                                  isExpanded: true,
                                  initialValue: _selectedCountry,
                                  decoration: const InputDecoration(
                                    labelText: 'País *',
                                  ),
                                  items: kPaisesCatalogo
                                      .map(
                                        (p) => DropdownMenuItem(
                                          value: p,
                                          child: Text(p),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: _saving
                                      ? null
                                      : (value) {
                                          if (value == null) return;
                                          setState(() {
                                            _selectedCountry = value;
                                            _selectedState = null;
                                          });
                                        },
                                  validator: (v) =>
                                      v == null ? 'Requerido.' : null,
                                );
                            final stateField = DropdownButtonFormField<String>(
                              isExpanded: true,
                              key: ValueKey('profile-state-$_selectedCountry'),
                              initialValue: _selectedState,
                              decoration: const InputDecoration(
                                labelText: 'Estado *',
                              ),
                              items:
                                  estadosParaPais(
                                        _selectedCountry,
                                        currentEstado: _selectedState,
                                      )
                                      .map(
                                        (e) => DropdownMenuItem(
                                          value: e,
                                          child: Text(e),
                                        ),
                                      )
                                      .toList(),
                              onChanged: _saving
                                  ? null
                                  : (v) => setState(() => _selectedState = v),
                              validator: (v) => v == null ? 'Requerido.' : null,
                            );
                            final cpField = TextFormField(
                              controller: _cp,
                              keyboardType: TextInputType.number,
                              maxLength: 5,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(5),
                              ],
                              decoration: const InputDecoration(
                                labelText: 'Código Postal *',
                                hintText: 'Ej. 36000 (5 dígitos)',
                                counterText: '',
                              ),
                              validator: (v) =>
                                  v != null && RegExp(r'^\d{5}$').hasMatch(v)
                                  ? null
                                  : '5 dígitos numéricos.',
                            );
                            final ocupacionField = TextFormField(
                              controller: _ocupacion,
                              maxLength: 100,
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'[a-zA-ZáéíóúÁÉÍÓÚñÑüÜ\s]'),
                                ),
                                LengthLimitingTextInputFormatter(100),
                              ],
                              decoration: const InputDecoration(
                                labelText: 'Ocupación *',
                                hintText: 'Ej. Ingeniero (solo letras)',
                                counterText: '',
                              ),
                              validator: (v) =>
                                  v != null &&
                                      v.trim().length >= 2 &&
                                      RegExp(r'^[a-zA-ZáéíóúÁÉÍÓÚñÑüÜ\s]+$')
                                          .hasMatch(v.trim())
                                  ? null
                                  : 'Solo letras, sin números ni símbolos.',
                            );
                            final empresaField = TextFormField(
                              controller: _empresa,
                              maxLength: 100,
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'[a-zA-Z0-9áéíóúÁÉÍÓÚñÑüÜ\s.,-]'),
                                ),
                                LengthLimitingTextInputFormatter(100),
                              ],
                              decoration: const InputDecoration(
                                labelText: 'Empresa *',
                                hintText: 'Ej. Soluciones Digitales S.A.',
                                counterText: '',
                              ),
                              validator: (v) =>
                                  v != null && v.trim().length >= 2
                                  ? null
                                  : 'Entre 2 y 100 caracteres.',
                            );

                            if (isCompact) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  calleField,
                                  const SizedBox(height: 14),
                                  Row(
                                    children: [
                                      Expanded(child: numExtField),
                                      const SizedBox(width: 10),
                                      Expanded(child: numIntField),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                  coloniaField,
                                  const SizedBox(height: 14),
                                  municipioField,
                                  const SizedBox(height: 14),
                                  countryField,
                                  const SizedBox(height: 14),
                                  stateField,
                                  const SizedBox(height: 14),
                                  cpField,
                                  const SizedBox(height: 14),
                                  ocupacionField,
                                  const SizedBox(height: 14),
                                  empresaField,
                                ],
                              );
                            }

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(flex: 2, child: calleField),
                                    const SizedBox(width: 10),
                                    Expanded(child: numExtField),
                                    const SizedBox(width: 10),
                                    Expanded(child: numIntField),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    Expanded(child: coloniaField),
                                    const SizedBox(width: 10),
                                    Expanded(child: municipioField),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    Expanded(child: countryField),
                                    const SizedBox(width: 10),
                                    Expanded(child: stateField),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                cpField,
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    Expanded(child: ocupacionField),
                                    const SizedBox(width: 10),
                                    Expanded(child: empresaField),
                                  ],
                                ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _ingreso,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          maxLength: 11,
                          inputFormatters: [
                            DecimalInputFormatter(),
                            LengthLimitingTextInputFormatter(11),
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Ingreso Mensual (\$ MXN) *',
                            hintText: 'Ej. 18500.00 (solo números)',
                            counterText: '',
                          ),
                          validator: (v) {
                            final n = double.tryParse(v ?? '');
                            return n != null && n > 0 && n <= 99999999.99
                                ? null
                                : 'Monto numérico mayor a cero.';
                          },
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 14),
                          _ErrorBanner(message: _error!),
                        ],
                        if (_success != null) ...[
                          const SizedBox(height: 14),
                          _NoticeBanner(message: _success!),
                        ],
                        const SizedBox(height: 20),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: kGoldButton,
                            foregroundColor: kTextDark,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: _saving ? null : _saveChanges,
                          child: _saving
                              ? const SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: kTextDark,
                                  ),
                                )
                              : const Text(
                                  'Guardar Modificaciones',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.gavel_rounded, color: kErrorFg, size: 22),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Derechos ARCO — Cancelación de Cuenta',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: kBrandNavy,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Puedes ejercer tu derecho de cancelación conforme a la LFPDPPP para dar de baja tu cuenta y credenciales de acceso.',
                        style: TextStyle(color: kTextMuted, fontSize: 13),
                      ),
                      const SizedBox(height: 14),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: kErrorFg,
                          side: const BorderSide(color: kErrorFg),
                        ),
                        onPressed: _saving ? null : _cancelAccountArco,
                        icon: const Icon(Icons.delete_forever_outlined),
                        label: const Text('Cancelar mi cuenta (Derechos ARCO)'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _readOnlyItem(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: Color(0xFF68788A)),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: kBrandNavy,
          ),
        ),
      ],
    );
  }
}

class _ForgotPasswordDialog extends StatefulWidget {
  const _ForgotPasswordDialog({required this.api, required this.initialEmail});

  final ApiService api;
  final String initialEmail;

  @override
  State<_ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<_ForgotPasswordDialog> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _newPassword = TextEditingController();
  final _confirmPassword = TextEditingController();

  int _step = 0; // 0: Correo, 1: Validar clave PIN, 2: Nueva contraseña
  bool _loading = false;
  String? _error;
  String? _success;

  @override
  void initState() {
    super.initState();
    _email.text = widget.initialEmail;
  }

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _newPassword.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  Future<void> _requestCode() async {
    if (!_email.text.contains('@')) {
      setState(() => _error = 'Escribe un correo electrónico válido.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _success = null;
    });
    try {
      await widget.api.requestPasswordRecovery(_email.text.trim());
      setState(() {
        _step = 1;
        _success = 'Código de verificación enviado a tu correo.';
      });
    } catch (e) {
      setState(() => _error = e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _validateCode() async {
    if (_code.text.trim().length != 6) {
      setState(() => _error = 'El código PIN debe tener 6 dígitos.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _success = null;
    });
    try {
      await widget.api.validatePasswordRecoveryCode(
        _email.text.trim(),
        _code.text.trim(),
      );
      setState(() {
        _step = 2;
        _success = 'Código validado. Ahora ingresa tu nueva contraseña.';
      });
    } catch (e) {
      setState(() => _error = e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _confirmReset() async {
    final pass = _newPassword.text;
    if (pass.length < 8 ||
        pass.length > 64 ||
        !RegExp(r'(?=.*[A-Z])').hasMatch(pass) ||
        !RegExp(r'(?=.*[a-z])').hasMatch(pass) ||
        !RegExp(r'(?=.*\d)').hasMatch(pass) ||
        !RegExp(r'(?=.*[@$!%*?&!#%&\x27()*+,\-./:;<=>?@\[\]^_`{|}~])')
            .hasMatch(pass)) {
      setState(
        () => _error =
            'La contraseña debe cumplir todos los requisitos de seguridad.',
      );
      return;
    }
    if (pass != _confirmPassword.text) {
      setState(() => _error = 'Las contraseñas no coinciden.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _success = null;
    });
    try {
      await widget.api.confirmPasswordRecovery(
        _email.text.trim(),
        _code.text.trim(),
        pass,
      );
      setState(() {
        _success =
            '¡Contraseña actualizada con éxito! Ya puedes iniciar sesión.';
      });
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      setState(() => _error = e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: const [
          Icon(Icons.lock_reset_rounded, color: kBrandNavy),
          SizedBox(width: 10),
          Text(
            'Restablecer Contraseña',
            style: TextStyle(
              color: kBrandNavy,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_step == 0) ...[
                const Text(
                  'Paso 1 de 3: Ingresa tu correo registrado para recibir un código de seguridad de 6 dígitos.',
                  style: TextStyle(color: Color(0xFF68788A), fontSize: 13),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  maxLength: 100,
                  inputFormatters: [
                    FilteringTextInputFormatter.deny(RegExp(r'\s')),
                    LengthLimitingTextInputFormatter(100),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Correo electrónico',
                    counterText: '',
                    prefixIcon: Icon(Icons.email_outlined, color: kBrandNavy),
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: kBrandNavy),
                  onPressed: _loading ? null : _requestCode,
                  child: _loading
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Enviar Código de Seguridad'),
                ),
              ] else if (_step == 1) ...[
                const Text(
                  'Paso 2 de 3: Ingresa la clave de 6 dígitos enviada a tu correo electrónico.',
                  style: TextStyle(color: Color(0xFF68788A), fontSize: 13),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _code,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    letterSpacing: 6,
                    fontWeight: FontWeight.bold,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Código PIN (6 dígitos)',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: kBrandNavy),
                  onPressed: _loading ? null : _validateCode,
                  child: _loading
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Validar Código'),
                ),
              ] else ...[
                const Text(
                  'Paso 3 de 3: Código verificado. Ingresa y confirma tu nueva contraseña.',
                  style: TextStyle(color: Color(0xFF68788A), fontSize: 13),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _newPassword,
                  obscureText: true,
                  maxLength: 64,
                  inputFormatters: [LengthLimitingTextInputFormatter(64)],
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Nueva contraseña',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _confirmPassword,
                  obscureText: true,
                  maxLength: 64,
                  inputFormatters: [LengthLimitingTextInputFormatter(64)],
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Confirmar nueva contraseña',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
                PasswordRequirementsList(
                  password: _newPassword.text,
                  confirmation: _confirmPassword.text,
                ),
                const SizedBox(height: 18),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: kGoldButton,
                    foregroundColor: kTextDark,
                  ),
                  onPressed: _loading ? null : _confirmReset,
                  child: _loading
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: kTextDark,
                          ),
                        )
                      : const Text(
                          'Actualizar Contraseña',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                _ErrorBanner(message: _error!),
              ],
              if (_success != null) ...[
                const SizedBox(height: 12),
                _NoticeBanner(message: _success!),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
      ],
    );
  }
}

class _Recover2faDialog extends StatefulWidget {
  const _Recover2faDialog({required this.api, required this.initialEmail});

  final ApiService api;
  final String initialEmail;

  @override
  State<_Recover2faDialog> createState() => _Recover2faDialogState();
}

class _Recover2faDialogState extends State<_Recover2faDialog> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();

  bool _codeSent = false;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _email.text = widget.initialEmail;
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _requestCode() async {
    if (!_email.text.contains('@') || _password.text.isEmpty) {
      setState(() => _error = 'Ingresa tu correo y contraseña actuales.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await widget.api.request2faRecovery(_email.text.trim(), _password.text);
      setState(() => _codeSent = true);
    } catch (e) {
      setState(() => _error = e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _confirmReset() async {
    if (_code.text.trim().length != 6) {
      setState(() => _error = 'Ingresa el código PIN de 6 dígitos.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.api.confirm2faRecovery(
        _email.text.trim(),
        _code.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(res);
    } catch (e) {
      setState(() => _error = e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: const [
          Icon(Icons.phonelink_erase_rounded, color: kBrandNavy),
          SizedBox(width: 10),
          Text(
            'Recuperar 2FA',
            style: TextStyle(
              color: kBrandNavy,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!_codeSent) ...[
                const Text(
                  'Si borraste o perdiste tu app Google Authenticator, confirma tu contraseña para recibir un PIN de reseteo a tu correo.',
                  style: TextStyle(color: Color(0xFF68788A), fontSize: 13),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Correo electrónico',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _password,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Contraseña actual',
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: kBrandNavy),
                  onPressed: _loading ? null : _requestCode,
                  child: _loading
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Enviar PIN de Recuperación'),
                ),
              ] else ...[
                const Text(
                  'Ingresa el PIN de 6 dígitos enviado a tu correo para restablecer y generar un nuevo código QR.',
                  style: TextStyle(color: Color(0xFF68788A), fontSize: 13),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _code,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    letterSpacing: 6,
                    fontWeight: FontWeight.bold,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'PIN de 6 dígitos',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: kGoldButton,
                    foregroundColor: kTextDark,
                  ),
                  onPressed: _loading ? null : _confirmReset,
                  child: _loading
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: kTextDark,
                          ),
                        )
                      : const Text(
                          'Restablecer 2FA y Ver QR',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                _ErrorBanner(message: _error!),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
      ],
    );
  }
}

class ApiService {
  ApiService(String baseUrl)
    : _baseUrl = baseUrl.replaceFirst(RegExp(r'/+$'), '');

  final String _baseUrl;

  Future<Map<String, dynamic>> registerCustomer(
    Map<String, dynamic> body,
  ) async {
    return _request('/clientes', body: body);
  }

  Future<bool> checkCustomerEmailAvailability(String email) async {
    final response = await _request(
      '/clientes/validar-correo',
      body: {'correo': email.trim().toLowerCase()},
    );
    final available = response['datos'];
    if (available is! bool) {
      throw const ApiException(
        'El backend devolvió una respuesta inválida al verificar el correo.',
      );
    }
    return available;
  }

  Future<bool> checkCustomerCurpAvailability(String curp) async {
    final response = await _request(
      '/clientes/validar-curp',
      body: {'curp': curp.trim().toUpperCase()},
    );
    final available = response['datos'];
    if (available is! bool) {
      throw const ApiException(
        'El backend devolvió una respuesta inválida al verificar la CURP.',
      );
    }
    return available;
  }

  Future<Map<String, dynamic>> login(String correo, String password) async {
    return _request(
      '/auth/login',
      body: {'correo': correo, 'password': password},
    );
  }

  Future<Map<String, dynamic>> syncProducts(String token) {
    return _request('/api/gestopago/sync', body: const {}, token: token);
  }

  Future<Map<String, dynamic>> verifyTwoFactor(
    String challengeId,
    String code,
  ) async {
    return _request(
      '/auth/2fa/verificar',
      body: {'challengeId': challengeId, 'codigo': code},
    );
  }

  Future<Map<String, dynamic>> replaceSession(String challengeId) {
    return _request(
      '/auth/sesion/reemplazar',
      body: {'challengeId': challengeId},
    );
  }

  Future<void> logout(String token) async {
    await _request('/auth/logout', body: const {}, token: token);
  }

  Future<void> requestPasswordRecovery(String email) async {
    await _request(
      '/auth/password/recuperar/solicitar',
      body: {'correo': email},
    );
  }

  Future<void> validatePasswordRecoveryCode(String email, String code) async {
    await _request(
      '/auth/password/recuperar/validar-codigo',
      body: {'correo': email, 'codigo': code},
    );
  }

  Future<void> confirmPasswordRecovery(
    String email,
    String code,
    String newPassword,
  ) async {
    await _request(
      '/auth/password/recuperar/confirmar',
      body: {'correo': email, 'codigo': code, 'nuevaPassword': newPassword},
    );
  }

  Future<void> request2faRecovery(String email, String password) async {
    await _request(
      '/auth/2fa/recuperar/solicitar',
      body: {'correo': email, 'password': password},
    );
  }

  Future<Map<String, dynamic>> confirm2faRecovery(
    String email,
    String code,
  ) async {
    return _request(
      '/auth/2fa/recuperar/confirmar',
      body: {'correo': email, 'codigo': code},
    );
  }

  Future<void> requestPurchasePin(
    String token, {
    required String concept,
    double? amount,
  }) async {
    await _request(
      '/api/gestopago/compra/solicitar-pin',
      body: {'concepto': concept, 'monto': ?amount},
      token: token,
    );
  }

  Future<Map<String, dynamic>> buyProduct(
    String token,
    Map<String, dynamic> body,
  ) {
    return _request('/api/gestopago/compra/ejecutar', body: body, token: token);
  }

  Future<List<Map<String, dynamic>>> history(
    String token, [
    String? accountNumber,
  ]) async {
    final response = await http.post(
      Uri.parse('$_baseUrl/api/gestopago/compra/historial'),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode(
        accountNumber != null && accountNumber.isNotEmpty
            ? {'numeroCuenta': accountNumber}
            : <String, dynamic>{},
      ),
    );
    final decoded = _decodeResponse(response);
    final data = decoded['datos'];
    if (data is! List) {
      return [];
    }
    return data
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<List<Map<String, dynamic>>> products(String token) async {
    final response = await http.get(
      Uri.parse('$_baseUrl/api/gestopago/getProductList'),
      headers: {'Authorization': 'Bearer $token'},
    );
    final json = _decodeResponse(response);
    final data = json['data'];
    if (data is! List) {
      throw const ApiException(
        'La respuesta del catálogo no contiene una lista de productos.',
      );
    }
    return data
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<Map<String, dynamic>> getCustomer(String token, String email) async {
    final res = await _request(
      '/clientes/consultar',
      body: {'bandera': 4, 'correo': email},
      token: token,
    );
    return res;
  }

  Future<Map<String, dynamic>> getAccountByNumber(
    String token,
    String numeroCuenta,
  ) async {
    return _request(
      '/cuentas/consultar',
      body: {'bandera': 1, 'numeroCuenta': numeroCuenta},
      token: token,
    );
  }

  Future<List<Map<String, dynamic>>> getActiveAccounts(String token) async {
    final res = await _request(
      '/cuentas/consultar',
      body: {'bandera': 3},
      token: token,
    );
    final data = res['datos'];
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return [];
  }

  Future<Map<String, dynamic>> updateCustomer(
    String token,
    Map<String, dynamic> body,
  ) async {
    final response = await http.put(
      Uri.parse('$_baseUrl/clientes/actualizar'),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode(body),
    );
    return _decodeResponse(response);
  }

  Future<Map<String, dynamic>> cancelCustomerAccount(
    String token,
    int clientId,
  ) async {
    final response = await http.put(
      Uri.parse('$_baseUrl/clientes/eliminar'),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({
        'id': clientId,
        'bandera': 1,
        'motivo': 'Cancelación voluntaria - Derechos ARCO',
      }),
    );
    return _decodeResponse(response);
  }

  Future<Map<String, dynamic>> _request(
    String path, {
    required Map<String, dynamic> body,
    String? token,
  }) async {
    final response = await http.post(
      Uri.parse('$_baseUrl$path'),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
      body: jsonEncode(body),
    );
    return _decodeResponse(response);
  }

  Map<String, dynamic> _decodeResponse(http.Response response) {
    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      if (response.statusCode == 401) {
        throw const ApiException(
          'Sesión no autorizada o token expirado (HTTP 401).',
          statusCode: 401,
        );
      }
      if (response.statusCode == 403) {
        throw const ApiException(
          'Acceso denegado por el servidor (HTTP 403).',
          statusCode: 403,
        );
      }
      throw ApiException(
        'El backend respondió con HTTP ${response.statusCode} y contenido no válido.',
        statusCode: response.statusCode,
      );
    }

    if (decoded is! Map) {
      throw ApiException(
        'El backend respondió con HTTP ${response.statusCode} y un formato inesperado.',
        statusCode: response.statusCode,
      );
    }
    final result = Map<String, dynamic>.from(decoded);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final details = result['datos'];
      throw ApiException(
        (result['mensaje'] ?? 'Error HTTP ${response.statusCode}').toString(),
        statusCode: response.statusCode,
        details: details is Map ? Map<String, dynamic>.from(details) : null,
      );
    }
    final payload = result['datos'];
    return payload is Map ? Map<String, dynamic>.from(payload) : result;
  }
}

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode, this.details});
  final String message;
  final int? statusCode;
  final Map<String, dynamic>? details;
  @override
  String toString() => message;
}

class _KpiSummaryCard extends StatelessWidget {
  const _KpiSummaryCard({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(color: kTextMuted, fontSize: 12),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    color: kBrandNavy,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _PurchaseOutcomeBanner extends StatelessWidget {
  const _PurchaseOutcomeBanner({
    required this.outcomeType,
    required this.message,
  });
  final String outcomeType;
  final String message;

  @override
  Widget build(BuildContext context) {
    final isPending = outcomeType == 'PENDIENTE';
    final isComm = outcomeType == 'COMUNICACION';

    final bgColor = isPending
        ? const Color(0xFFFFFBEB)
        : (isComm ? const Color(0xFFFFF7ED) : const Color(0xFFFFF0EF));
    final borderColor = isPending
        ? const Color(0xFFFDE68A)
        : (isComm ? const Color(0xFFFED7AA) : const Color(0xFFFFD1CC));
    final iconColor = isPending
        ? const Color(0xFFB45309)
        : (isComm ? const Color(0xFFC2410C) : const Color(0xFFB42318));
    final title = isPending
        ? 'Compra Pendiente / Sin Confirmar'
        : (isComm ? 'Error de Comunicación' : 'Compra Rechazada');
    final icon = isPending
        ? Icons.hourglass_top_rounded
        : (isComm ? Icons.wifi_off_rounded : Icons.cancel_outlined);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: iconColor, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: iconColor,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(message, style: TextStyle(color: iconColor, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFFFF0EF),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: const Color(0xFFFFD1CC)),
    ),
    child: Row(
      children: [
        const Icon(Icons.error_outline, color: Color(0xFFB42318), size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            message,
            style: const TextStyle(
              color: Color(0xFF8F1D14),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    ),
  );
}

class _NoticeBanner extends StatelessWidget {
  const _NoticeBanner({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFEFF8FF),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: const Color(0xFFB2DDFF)),
    ),
    child: Row(
      children: [
        const Icon(Icons.info_outline, color: Color(0xFF175CD3), size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            message,
            style: const TextStyle(
              color: Color(0xFF1849A9),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    ),
  );
}

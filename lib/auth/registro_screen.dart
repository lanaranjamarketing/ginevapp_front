import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/api_service.dart';
import '../core/theme_service.dart';
import '../core/role_router.dart';

class RegistroScreen extends StatefulWidget {
  const RegistroScreen({super.key});

  @override
  State<RegistroScreen> createState() => _RegistroScreenState();
}

class _RegistroScreenState extends State<RegistroScreen> {
  int _pasoActual = 1;
  bool _cargando = false;
  bool _consultandoCedula = false;
  bool _datosPrecargados = false;

  // Paso 1: Identificación y WhatsApp
  String _tipoId = 'V';
  final _cedulaCtrl = TextEditingController();
  String _paisSeleccionadoId = 'VE';
  final _telefonoCtrl = TextEditingController();

  // Paso 2: Datos Personales
  final _nombreCtrl = TextEditingController();
  final _segundoNombreCtrl = TextEditingController();
  final _apellidoCtrl = TextEditingController();
  final _segundoApellidoCtrl = TextEditingController();
  String _sexo = 'Femenino';
  DateTime? _fechaNacimiento;
  final _emailCtrl = TextEditingController();

  // Paso 3: Código OTP
  final _codigoOtpCtrl = TextEditingController();

  static const List _paises = [
    {'id': 'VE', 'nombre': 'Venezuela', 'codigo': '58'},
    {'id': 'US', 'nombre': 'Estados Unidos', 'codigo': '1'},
    {'id': 'CA', 'nombre': 'Canadá', 'codigo': '1'},
    {'id': 'CO', 'nombre': 'Colombia', 'codigo': '57'},
    {'id': 'ES', 'nombre': 'España', 'codigo': '34'},
    {'id': 'AR', 'nombre': 'Argentina', 'codigo': '54'},
    {'id': 'CL', 'nombre': 'Chile', 'codigo': '56'},
    {'id': 'PE', 'nombre': 'Perú', 'codigo': '51'},
    {'id': 'EC', 'nombre': 'Ecuador', 'codigo': '593'},
    {'id': 'PA', 'nombre': 'Panamá', 'codigo': '507'},
    {'id': 'MX', 'nombre': 'México', 'codigo': '52'},
    {'id': 'DO', 'nombre': 'República Dominicana', 'codigo': '1809'},
    {'id': 'CR', 'nombre': 'Costa Rica', 'codigo': '506'},
    {'id': 'BR', 'nombre': 'Brasil', 'codigo': '55'},
    {'id': 'UY', 'nombre': 'Uruguay', 'codigo': '598'},
    {'id': 'PY', 'nombre': 'Paraguay', 'codigo': '595'},
    {'id': 'BO', 'nombre': 'Bolivia', 'codigo': '591'},
    {'id': 'GT', 'nombre': 'Guatemala', 'codigo': '502'},
    {'id': 'HN', 'nombre': 'Honduras', 'codigo': '504'},
    {'id': 'SV', 'nombre': 'El Salvador', 'codigo': '503'},
    {'id': 'NI', 'nombre': 'Nicaragua', 'codigo': '505'},
    {'id': 'PR', 'nombre': 'Puerto Rico', 'codigo': '1787'},
    {'id': 'IT', 'nombre': 'Italia', 'codigo': '39'},
    {'id': 'PT', 'nombre': 'Portugal', 'codigo': '351'},
    {'id': 'FR', 'nombre': 'Francia', 'codigo': '33'},
    {'id': 'DE', 'nombre': 'Alemania', 'codigo': '49'},
    {'id': 'GB', 'nombre': 'Reino Unido', 'codigo': '44'},
  ];

  String get _prefijoPaisActual {
    for (final p in _paises) {
      if (p['id'] == _paisSeleccionadoId) {
        return (p['codigo'] ?? '58').toString();
      }
    }
    return '58';
  }

  /// Devuelve el número limpio sin '+', sin espacios y sin '0' inicial.
  /// - Venezuela (+58) + "04161236544" -> "584161236544"
  /// - Estados Unidos (+1) + "3477976885" -> "13477976885"
  String get _whatsappCompleto {
    final prefijo = _prefijoPaisActual;
    var limpio = _telefonoCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
    limpio = limpio.replaceFirst(RegExp(r'^0+'), '');
    return '$prefijo$limpio';
  }

  @override
  void dispose() {
    _cedulaCtrl.dispose();
    _telefonoCtrl.dispose();
    _nombreCtrl.dispose();
    _segundoNombreCtrl.dispose();
    _apellidoCtrl.dispose();
    _segundoApellidoCtrl.dispose();
    _emailCtrl.dispose();
    _codigoOtpCtrl.dispose();
    super.dispose();
  }

  DateTime? _parsearFechaApi(String raw) {
    final limpio = raw.trim();
    if (limpio.isEmpty) return null;

    // Formato ISO: YYYY-MM-DD
    final isoMatch = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(limpio);
    if (isoMatch != null) {
      final y = int.tryParse(isoMatch.group(1)!);
      final m = int.tryParse(isoMatch.group(2)!);
      final d = int.tryParse(isoMatch.group(3)!);
      if (y != null && m != null && d != null && y >= 1920 && y <= DateTime.now().year) {
        return DateTime(y, m, d);
      }
    }

    // Formato DD/MM/YYYY o DD-MM-YYYY
    final latMatch = RegExp(r'^(\d{1,2})[\/\-](\d{1,2})[\/\-](\d{4})').firstMatch(limpio);
    if (latMatch != null) {
      final d = int.tryParse(latMatch.group(1)!);
      final m = int.tryParse(latMatch.group(2)!);
      final y = int.tryParse(latMatch.group(3)!);
      if (y != null && m != null && d != null && y >= 1920 && y <= DateTime.now().year) {
        return DateTime(y, m, d);
      }
    }

    return null;
  }

  Future<void> _avanzarAPaso2() async {
    final telSoloDigitos = _telefonoCtrl.text
        .replaceAll(RegExp(r'[^0-9]'), '')
        .replaceFirst(RegExp(r'^0+'), '');

    final cedulaIngresada = _cedulaCtrl.text.trim();

    if (cedulaIngresada.isEmpty || telSoloDigitos.length < 7) {
      _mostrarAlerta(
        'Ingrese un número de identificación y un WhatsApp válido',
        esError: true,
      );
      return;
    }

    // Consultar automáticamente si es cédula venezolana (V o E)
    if (_tipoId == 'V' || _tipoId == 'E') {
      final cedulaNumerica = cedulaIngresada.replaceAll(RegExp(r'[^0-9]'), '');
      if (cedulaNumerica.length >= 5) {
        setState(() => _consultandoCedula = true);
        final res = await ApiService.consultarCedulaVenezuela(
          tipoIdentificacion: _tipoId,
          cedula: cedulaNumerica,
        );
        if (!mounted) return;
        setState(() => _consultandoCedula = false);

        if (res is Map && res['ya_existe'] == true) {
          _mostrarAlerta(
            (res['mensaje'] ?? 'Este número de cédula ya se encuentra registrado.').toString(),
            esError: true,
          );
          return;
        }

        if (res is Map && res['encontrado'] == true) {
          final rawDatos = res['data'] is Map
              ? res['data'] as Map
              : (res['datos'] is Map ? res['datos'] as Map : res);

          final pNombre = (rawDatos['nombre'] ?? rawDatos['primer_nombre'] ?? '').toString().trim();
          final sNombre = (rawDatos['segundo_nombre'] ?? '').toString().trim();
          final pApellido = (rawDatos['apellido'] ?? rawDatos['primer_apellido'] ?? '').toString().trim();
          final sApellido = (rawDatos['segundo_apellido'] ?? '').toString().trim();
          final sexoApi = (rawDatos['sexo'] ?? '').toString().trim();
          final fnacApi = (rawDatos['fecha_nacimiento'] ?? '').toString().trim();
          final emailApi = (rawDatos['email'] ?? '').toString().trim();

          if (pNombre.isNotEmpty) _nombreCtrl.text = pNombre;
          if (sNombre.isNotEmpty) _segundoNombreCtrl.text = sNombre;
          if (pApellido.isNotEmpty) _apellidoCtrl.text = pApellido;
          if (sApellido.isNotEmpty) _segundoApellidoCtrl.text = sApellido;
          if (emailApi.isNotEmpty && _emailCtrl.text.trim().isEmpty) {
            _emailCtrl.text = emailApi;
          }

          if (sexoApi.toLowerCase().startsWith('m')) {
            _sexo = 'Masculino';
          } else if (sexoApi.toLowerCase().startsWith('f')) {
            _sexo = 'Femenino';
          }

          final fechaParsed = _parsearFechaApi(fnacApi);
          if (fechaParsed != null) {
            _fechaNacimiento = fechaParsed;
          }

          setState(() {
            _datosPrecargados = pNombre.isNotEmpty || pApellido.isNotEmpty;
            _pasoActual = 2;
          });
          return;
        }
      }
    }

    setState(() {
      _datosPrecargados = false;
      _pasoActual = 2;
    });
  }

  Future _enviarCodigoRegistro() async {
    if (_nombreCtrl.text.trim().isEmpty ||
        _apellidoCtrl.text.trim().isEmpty ||
        _fechaNacimiento == null ||
        _emailCtrl.text.trim().isEmpty) {
      _mostrarAlerta('Complete todos los campos obligatorios', esError: true);
      return;
    }

    setState(() => _cargando = true);
    final res = await ApiService.registroEnviarOtp(
      _cedulaCtrl.text.trim(),
      _whatsappCompleto,
    );
    if (!mounted) return;
    setState(() => _cargando = false);

    if (res['status'] == 'success') {
      setState(() => _pasoActual = 3);
      _mostrarAlerta(res['mensaje'] ?? 'Revise su WhatsApp para ver el código');
    } else {
      _mostrarAlerta(
        res['mensaje'] ?? 'No se pudo procesar el registro',
        esError: true,
      );
    }
  }

  Future _completarRegistro() async {
    if (_codigoOtpCtrl.text.trim().length < 6) {
      _mostrarAlerta('Ingrese el código de 6 dígitos', esError: true);
      return;
    }

    setState(() => _cargando = true);
    final fNacStr =
        '${_fechaNacimiento!.year}-${_fechaNacimiento!.month.toString().padLeft(2, '0')}-${_fechaNacimiento!.day.toString().padLeft(2, '0')}';

    final res = await ApiService.registroCompletar({
      'tipo_identificacion': _tipoId,
      'cedula': _cedulaCtrl.text.trim(),
      'whatsapp': _whatsappCompleto,
      'nombre': _nombreCtrl.text.trim(),
      'segundo_nombre': _segundoNombreCtrl.text.trim(),
      'apellido': _apellidoCtrl.text.trim(),
      'segundo_apellido': _segundoApellidoCtrl.text.trim(),
      'sexo': _sexo,
      'fecha_nacimiento': fNacStr,
      'email': _emailCtrl.text.trim(),
      'codigo': _codigoOtpCtrl.text.trim(),
    });
    if (!mounted) return;
    setState(() => _cargando = false);

    if (res['status'] == 'success' && mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => RoleRouter(usuario: res['usuario'])),
        (route) => false,
      );
    } else {
      _mostrarAlerta(res['mensaje'] ?? 'Código inválido', esError: true);
    }
  }

  Future _seleccionarFechaNacimiento() async {
    final tema = AppThemeController.instance;
    final seleccionada = await showDatePicker(
      context: context,
      initialDate: _fechaNacimiento ?? DateTime(1995, 1, 1),
      firstDate: DateTime(1920),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
              primary: tema.primary,
              onPrimary: Colors.white,
              onSurface: tema.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );
    if (seleccionada != null) {
      setState(() => _fechaNacimiento = seleccionada);
    }
  }

  void _mostrarAlerta(String msg, {bool esError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor:
            esError ? Colors.red.shade700 : AppThemeController.instance.primary,
      ),
    );
  }

  InputDecoration _decoracionCampo(
    AppThemeController tema, {
    required String label,
    String? hint,
    String? prefixText,
    Widget? prefixIcon,
    Widget? suffixIcon,
    String? counterText,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixText: prefixText,
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      counterText: counterText,
      filled: true,
      fillColor: tema.surface,
      labelStyle: TextStyle(color: tema.textSecondary),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: tema.borderSoft),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: tema.primary, width: 1.8),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;

    return Scaffold(
      backgroundColor: tema.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: tema.textPrimary,
        title: Text(
          'Registro de Paciente',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: tema.textPrimary,
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Container(
                padding: const EdgeInsets.all(26),
                decoration: BoxDecoration(
                  color: tema.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: tema.borderSoft),
                  boxShadow: [
                    BoxShadow(
                      color: tema.primaryDark.withValues(alpha: 0.08),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: tema.primary,
                      child: Padding(
                        padding: const EdgeInsets.all(11),
                        child: Image.asset(
                          'assets/icon/Gdegineavppwhite.png',
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _indicadorPaso(tema, 1, 'Identidad'),
                        _lineaPaso(tema, _pasoActual >= 2),
                        _indicadorPaso(tema, 2, 'Datos'),
                        _lineaPaso(tema, _pasoActual >= 3),
                        _indicadorPaso(tema, 3, 'WhatsApp'),
                      ],
                    ),
                    const SizedBox(height: 24),
                    if (_pasoActual == 1) _construirPaso1(tema),
                    if (_pasoActual == 2) _construirPaso2(tema),
                    if (_pasoActual == 3) _construirPaso3(tema),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _indicadorPaso(AppThemeController tema, int numero, String titulo) {
    final activo = _pasoActual >= numero;
    return Column(
      children: [
        CircleAvatar(
          radius: 16,
          backgroundColor: activo ? tema.primary : tema.borderSoft,
          child: Text(
            '$numero',
            style: TextStyle(
              color: activo ? Colors.white : tema.textSecondary,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          titulo,
          style: TextStyle(
            fontSize: 11,
            fontWeight: activo ? FontWeight.w600 : FontWeight.normal,
            color: activo ? tema.primary : tema.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _lineaPaso(AppThemeController tema, bool activo) {
    return Container(
      width: 36,
      height: 2,
      margin: const EdgeInsets.only(bottom: 16, left: 6, right: 6),
      color: activo ? tema.primary : tema.borderSoft,
    );
  }

  Widget _construirPaso1(AppThemeController tema) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Paso 1: Identificación Única',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: tema.textPrimary,
          ),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          initialValue: _tipoId,
          isExpanded: true,
          decoration: _decoracionCampo(
            tema,
            label: 'Tipo de Identificación',
            prefixIcon: Icon(Icons.badge_outlined, color: tema.primary),
          ),
          items: const [
            DropdownMenuItem(value: 'V', child: Text('Venezolano (V)')),
            DropdownMenuItem(value: 'E', child: Text('Extranjero (E)')),
            DropdownMenuItem(value: 'P', child: Text('Pasaporte (P)')),
            DropdownMenuItem(value: 'J', child: Text('Jurídico / RIF (J)')),
          ],
          onChanged: _consultandoCedula
              ? null
              : (v) => setState(() => _tipoId = v ?? 'V'),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _cedulaCtrl,
          enabled: !_consultandoCedula,
          decoration: _decoracionCampo(
            tema,
            label: 'Número de Identificación',
            hint: 'Cédula, Pasaporte o Licencia',
            prefixIcon: Icon(Icons.numbers_rounded, color: tema.primary),
          ),
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          initialValue: _paisSeleccionadoId,
          isExpanded: true,
          decoration: _decoracionCampo(
            tema,
            label: 'País / Código de Área',
            prefixIcon: Icon(Icons.public_rounded, color: tema.primary),
          ),
          items: _paises
              .map((p) => DropdownMenuItem<String>(
                    value: p['id'].toString(),
                    child: Text(
                      '${p['nombre']} (+${p['codigo']})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ))
              .toList(),
          onChanged: _consultandoCedula
              ? null
              : (v) => setState(() => _paisSeleccionadoId = v ?? 'VE'),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _telefonoCtrl,
          enabled: !_consultandoCedula,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (_) => setState(() {}),
          decoration: _decoracionCampo(
            tema,
            label: 'Número de WhatsApp',
            hint: _paisSeleccionadoId == 'VE' ? 'Ej: 4161236544' : 'Ej: 3477976885',
            prefixText: '+$_prefijoPaisActual ',
            prefixIcon: Icon(Icons.phone_android_rounded, color: tema.primary),
          ),
        ),
        if (_telefonoCtrl.text.trim().isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            'Formato de registro: $_whatsappCompleto',
            style: TextStyle(
              fontSize: 12,
              color: tema.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
        const SizedBox(height: 22),
        SizedBox(
          height: 48,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: tema.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: _consultandoCedula ? null : _avanzarAPaso2,
            child: _consultandoCedula
                ? const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      ),
                      SizedBox(width: 10),
                      Text(
                        'Consultando identidad...',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                    ],
                  )
                : const Text(
                    'Siguiente',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _construirPaso2(AppThemeController tema) {
    final textoFecha = _fechaNacimiento == null
        ? 'Seleccionar fecha de nacimiento'
        : '${_fechaNacimiento!.day.toString().padLeft(2, '0')}/${_fechaNacimiento!.month.toString().padLeft(2, '0')}/${_fechaNacimiento!.year}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Paso 2: Datos Personales',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: tema.textPrimary,
          ),
        ),
        if (_datosPrecargados) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: tema.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tema.primary.withValues(alpha: 0.25)),
            ),
            child: Row(
              children: [
                Icon(Icons.verified_user_outlined, size: 18, color: tema.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Datos precargados automáticamente. Verifica o completa los campos restantes.',
                    style: TextStyle(
                      fontSize: 12,
                      color: tema.primary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _nombreCtrl,
                decoration: _decoracionCampo(tema, label: 'Primer Nombre *'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _segundoNombreCtrl,
                decoration: _decoracionCampo(tema, label: 'Segundo Nombre'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _apellidoCtrl,
                decoration: _decoracionCampo(tema, label: 'Primer Apellido *'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _segundoApellidoCtrl,
                decoration: _decoracionCampo(tema, label: 'Segundo Apellido'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _sexo,
          decoration: _decoracionCampo(tema, label: 'Sexo *'),
          items: const [
            DropdownMenuItem(value: 'Femenino', child: Text('Femenino')),
            DropdownMenuItem(value: 'Masculino', child: Text('Masculino')),
            DropdownMenuItem(value: 'Otro', child: Text('Otro')),
          ],
          onChanged: (v) => setState(() => _sexo = v ?? 'Femenino'),
        ),
        const SizedBox(height: 12),
        InkWell(
          onTap: _seleccionarFechaNacimiento,
          borderRadius: BorderRadius.circular(12),
          child: InputDecorator(
            decoration: _decoracionCampo(
              tema,
              label: 'Fecha de Nacimiento *',
              suffixIcon: Icon(Icons.calendar_today, size: 20, color: tema.primary),
            ),
            child: Text(
              textoFecha,
              style: TextStyle(
                color: _fechaNacimiento == null ? tema.textSecondary : tema.textPrimary,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _emailCtrl,
          keyboardType: TextInputType.emailAddress,
          decoration: _decoracionCampo(
            tema,
            label: 'Correo Electrónico *',
            prefixIcon: Icon(Icons.email_outlined, color: tema.primary),
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: tema.primary,
                  side: BorderSide(color: tema.primary),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _cargando ? null : () => setState(() => _pasoActual = 1),
                child: const Text(
                  'Anterior',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _cargando ? null : _enviarCodigoRegistro,
                child: _cargando
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Text(
                        'Registrarse',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _construirPaso3(AppThemeController tema) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: tema.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            'Por favor, revise su WhatsApp ($_whatsappCompleto). Le hemos enviado un código de confirmación de 6 dígitos.',
            style: TextStyle(
              color: tema.primary,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _codigoOtpCtrl,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          maxLength: 6,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 24,
            letterSpacing: 8,
            fontWeight: FontWeight.bold,
            color: tema.textPrimary,
          ),
          decoration: _decoracionCampo(
            tema,
            label: 'Código de Confirmación',
            counterText: '',
          ),
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 48,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: tema.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: _cargando ? null : _completarRegistro,
            child: _cargando
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                : const Text(
                    'Ingresar al Sistema',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
          ),
        ),
      ],
    );
  }
}
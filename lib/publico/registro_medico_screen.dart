import 'package:flutter/material.dart';
import '../core/api_service.dart';
import '../core/role_router.dart';

class RegistroMedicoScreen extends StatefulWidget {
  const RegistroMedicoScreen({super.key});

  @override
  State<RegistroMedicoScreen> createState() => _RegistroMedicoScreenState();
}

class _RegistroMedicoScreenState extends State<RegistroMedicoScreen> {
  int _pasoActual = 0; // 0: Validación SACS | 1: Perfil Médico y OTP | 2: Plan Básico 30 días gratis
  bool _cargando = false;
  bool _sacsVerificado = false;
  bool _otpEnviado = false;

  String _paisSeleccionado = 'Venezuela';
  String _tipoIdentificacion = 'V';
  String _sexoSeleccionado = 'Femenino';
  String _codigoPaisWa = '58';
  String? _especialidadSeleccionada;
  String? _universidadSeleccionada;

  final _cedulaCtrl = TextEditingController();
  final _nombreCtrl = TextEditingController();
  final _segundoNombreCtrl = TextEditingController();
  final _apellidoCtrl = TextEditingController();
  final _segundoApellidoCtrl = TextEditingController();
  final _fechaNacCtrl = TextEditingController();
  final _ocupacionCtrl = TextEditingController();
  final _mppsCtrl = TextEditingController();
  final _cmmCtrl = TextEditingController();
  final _rifCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _whatsappCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();

  List _especialidadesCatalogo = [];

  final List _paises = [
    'Venezuela',
    'Colombia',
    'España',
    'Chile',
    'Argentina',
    'Perú',
    'Ecuador',
    'México',
    'Panamá',
    'Estados Unidos',
    'Brasil',
    'Uruguay',
    'Paraguay',
    'Bolivia',
    'Costa Rica',
    'República Dominicana',
    'Guatemala',
    'Honduras',
    'El Salvador',
    'Nicaragua',
    'Puerto Rico',
    'Canadá',
    'Portugal',
    'Italia',
    'Francia',
    'Alemania',
    'Reino Unido',
    'Otro',
  ];

  final List _universidadesVenezuela = [
    'Universidad Central de Venezuela (UCV)',
    'Universidad de Los Andes (ULA)',
    'Universidad del Zulia (LUZ)',
    'Universidad de Carabobo (UC)',
    'Universidad de Oriente (UDO)',
    'Universidad Centroccidental Lisandro Alvarado (UCLA)',
    'Universidad Nacional Experimental Francisco de Miranda (UNEFM)',
    'Universidad Nacional Experimental Rómulo Gallegos (UNERG)',
    'Universidad Nacional Experimental de los Llanos Centrales Rómulo Gallegos',
    'Universidad Nacional Experimental de Guayana (UNEG)',
    'Universidad Nacional Experimental Politécnica de la Fuerza Armada (UNEFA)',
    'Universidad de las Ciencias de la Salud Hugo Chávez Frías (UCS)',
    'Escuela Latinoamericana de Medicina Dr. Salvador Allende (ELAM)',
    'Universidad Católica Andrés Bello (UCAB)',
    'Universidad Metropolitana (UNIMET)',
    'Universidad Monteávila (UMA)',
    'Universidad Santa María (USM)',
    'Universidad José Antonio Páez (UJAP)',
    'Universidad Arturo Michelena (UAM)',
    'Universidad Rafael Urdaneta (URU)',
    'Universidad Dr. Rafael Belloso Chacín (URBE)',
    'Universidad Católica del Táchira (UCAT)',
    'Universidad Nacional Experimental del Táchira (UNET)',
    'Universidad Yacambú (UNY)',
    'Universidad Fermín Toro (UFT)',
    'Universidad Bicentenaria de Aragua (UBA)',
    'Universidad Gran Mariscal de Ayacucho (UGMA)',
    'Universidad de Margarita (UNIMAR)',
    'Universidad Tecnológica del Centro (UNITEC)',
    'Otra Universidad (Extranjera / Reválida)',
  ];

  final List _codigosWaCompletos = [
    {'pais': 'Venezuela (+58)', 'cod': '58'},
    {'pais': 'Estados Unidos / Canadá (+1)', 'cod': '1'},
    {'pais': 'Colombia (+57)', 'cod': '57'},
    {'pais': 'España (+34)', 'cod': '34'},
    {'pais': 'Chile (+56)', 'cod': '56'},
    {'pais': 'Argentina (+54)', 'cod': '54'},
    {'pais': 'Perú (+51)', 'cod': '51'},
    {'pais': 'Ecuador (+593)', 'cod': '593'},
    {'pais': 'México (+52)', 'cod': '52'},
    {'pais': 'Panamá (+507)', 'cod': '507'},
    {'pais': 'Brasil (+55)', 'cod': '55'},
    {'pais': 'Uruguay (+598)', 'cod': '598'},
    {'pais': 'Paraguay (+595)', 'cod': '595'},
    {'pais': 'Bolivia (+591)', 'cod': '591'},
    {'pais': 'Costa Rica (+506)', 'cod': '506'},
    {'pais': 'Rep. Dominicana (+1809)', 'cod': '1809'},
    {'pais': 'Guatemala (+502)', 'cod': '502'},
    {'pais': 'Honduras (+504)', 'cod': '504'},
    {'pais': 'El Salvador (+503)', 'cod': '503'},
    {'pais': 'Nicaragua (+505)', 'cod': '505'},
    {'pais': 'Cuba (+53)', 'cod': '53'},
    {'pais': 'Portugal (+351)', 'cod': '351'},
    {'pais': 'Italia (+39)', 'cod': '39'},
    {'pais': 'Francia (+33)', 'cod': '33'},
    {'pais': 'Alemania (+49)', 'cod': '49'},
    {'pais': 'Reino Unido (+44)', 'cod': '44'},
    {'pais': 'Suiza (+41)', 'cod': '41'},
    {'pais': 'Países Bajos (+31)', 'cod': '31'},
    {'pais': 'Bélgica (+32)', 'cod': '32'},
    {'pais': 'Australia (+61)', 'cod': '61'},
    {'pais': 'Japón (+81)', 'cod': '81'},
    {'pais': 'China (+86)', 'cod': '86'},
    {'pais': 'India (+91)', 'cod': '91'},
    {'pais': 'Emiratos Árabes (+971)', 'cod': '971'},
    {'pais': 'Israel (+972)', 'cod': '972'},
    {'pais': 'Sudáfrica (+27)', 'cod': '27'},
  ];

  @override
  void initState() {
    super.initState();
    _cargarEspecialidadesCatalogo();
  }

  Future<void> _cargarEspecialidadesCatalogo() async {
    try {
      final res = await ApiService.obtenerCatalogos();
      if (!mounted) return;
      if (res is Map) {
        final rawList = res['especialidades'] ??
            (res['data'] is Map ? res['data']['especialidades'] : null);
        if (rawList is List) {
          final nombres = <String>[];
          for (final item in rawList) {
            if (item is Map) {
              final n = (item['nombre'] ?? item['especialidad'] ?? item['titulo'] ?? '').toString().trim();
              if (n.isNotEmpty && !nombres.contains(n)) nombres.add(n);
            } else if (item != null) {
              final n = item.toString().trim();
              if (n.isNotEmpty && !nombres.contains(n)) nombres.add(n);
            }
          }
          if (nombres.isNotEmpty) {
            setState(() => _especialidadesCatalogo = nombres);
          }
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _cedulaCtrl.dispose();
    _nombreCtrl.dispose();
    _segundoNombreCtrl.dispose();
    _apellidoCtrl.dispose();
    _segundoApellidoCtrl.dispose();
    _fechaNacCtrl.dispose();
    _ocupacionCtrl.dispose();
    _mppsCtrl.dispose();
    _cmmCtrl.dispose();
    _rifCtrl.dispose();
    _emailCtrl.dispose();
    _whatsappCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  void _mostrarMensaje(String texto, {bool esError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(texto),
        backgroundColor: esError ? Colors.red.shade700 : const Color(0xFF0F766E),
      ),
    );
  }

  String _normalizarWhatsappPreview(String codigoPais, String rawTel) {
    final cod = codigoPais.replaceAll(RegExp(r'\D+'), '');
    var num = rawTel.replaceAll(RegExp(r'\D+'), '');
    if (num.startsWith(cod) && num.length > cod.length + 5) {
      num = num.substring(cod.length);
    }
    num = num.replaceFirst(RegExp(r'^0+'), '');
    return '$cod$num';
  }

  Future<void> _validarIdentidadSacs() async {
    final cedula = _cedulaCtrl.text.trim();
    if (cedula.isEmpty) {
      _mostrarMensaje('Ingresa tu número de documento de identidad.', esError: true);
      return;
    }

    setState(() => _cargando = true);
    final res = await ApiService.validarMedicoSacs(
      pais: _paisSeleccionado,
      tipoIdentificacion: _tipoIdentificacion,
      cedula: cedula,
    );
    if (!mounted) return;
    setState(() => _cargando = false);

    final status = (res['status'] ?? '').toString();
    if (status == 'success') {
      final data = res['data'] is Map ? res['data'] as Map : {};
      setState(() {
        _sacsVerificado = res['sacs_verificado'] == true;
        _nombreCtrl.text = (data['nombre'] ?? '').toString();
        _segundoNombreCtrl.text = (data['segundo_nombre'] ?? '').toString();
        _apellidoCtrl.text = (data['apellido'] ?? '').toString();
        _segundoApellidoCtrl.text = (data['segundo_apellido'] ?? '').toString();
        _ocupacionCtrl.text = (data['ocupacion'] ?? '').toString();
        _mppsCtrl.text = (data['mpps'] ?? '').toString();
        _pasoActual = 1;
      });
      _mostrarMensaje(
        (res['mensaje'] ?? 'Profesional Verificado y Acreditado').toString(),
      );
    } else {
      _mostrarMensaje(
        (res['mensaje'] ?? 'Tu documento de identidad no pertenece a un médico acreditado en Venezuela.').toString(),
        esError: true,
      );
    }
  }

  Future<void> _enviarCodigoOtp() async {
    if (_whatsappCtrl.text.trim().length < 6) {
      _mostrarMensaje('Ingresa un número de WhatsApp válido.', esError: true);
      return;
    }
    setState(() => _cargando = true);
    final res = await ApiService.enviarOtpRegistroMedico(
      codigoPais: _codigoPaisWa,
      whatsapp: _whatsappCtrl.text.trim(),
      email: _emailCtrl.text.trim(),
      cedula: _cedulaCtrl.text.trim(),
    );
    if (!mounted) return;
    setState(() => _cargando = false);

    if (res['status'] == 'success') {
      setState(() => _otpEnviado = true);
      _mostrarMensaje((res['mensaje'] ?? 'Código enviado a tu WhatsApp.').toString());
    } else {
      _mostrarMensaje((res['mensaje'] ?? 'Error al enviar código OTP.').toString(), esError: true);
    }
  }

  void _avanzarAPasoSuscripcion() {
    if (_nombreCtrl.text.trim().isEmpty ||
        _apellidoCtrl.text.trim().isEmpty ||
        _ocupacionCtrl.text.trim().isEmpty ||
        (_especialidadSeleccionada == null || _especialidadSeleccionada!.isEmpty) ||
        _mppsCtrl.text.trim().isEmpty) {
      _mostrarMensaje(
        'Completa Nombre, Apellido, Profesión/Ocupación, Especialidad y Matrícula MPPS.',
        esError: true,
      );
      return;
    }
    if (!_otpEnviado || _otpCtrl.text.trim().length < 4) {
      _mostrarMensaje('Solicita e ingresa el código de verificación enviado a tu WhatsApp.', esError: true);
      return;
    }
    setState(() => _pasoActual = 2);
  }

  Future<void> _finalizarYActivarTrial() async {
    setState(() => _cargando = true);
    final res = await ApiService.completarRegistroMedico({
      'pais': _paisSeleccionado,
      'tipo_identificacion': _tipoIdentificacion,
      'cedula': _cedulaCtrl.text.trim(),
      'nombre': _nombreCtrl.text.trim(),
      'segundo_nombre': _segundoNombreCtrl.text.trim(),
      'apellido': _apellidoCtrl.text.trim(),
      'segundo_apellido': _segundoApellidoCtrl.text.trim(),
      'sexo': _sexoSeleccionado,
      'fecha_nacimiento': _fechaNacCtrl.text.trim(),
      'ocupacion': _ocupacionCtrl.text.trim(),
      'especialidad': _especialidadSeleccionada ?? '',
      'universidad': _universidadSeleccionada ?? '',
      'mpps': _mppsCtrl.text.trim(),
      'cmm': _cmmCtrl.text.trim(),
      'rif': _rifCtrl.text.trim(),
      'email': _emailCtrl.text.trim(),
      'codigo_pais': _codigoPaisWa,
      'whatsapp': _whatsappCtrl.text.trim(),
      'codigo_otp': _otpCtrl.text.trim(),
      'sacs_verificado': _sacsVerificado,
    });
    if (!mounted) return;
    setState(() => _cargando = false);

    if (res['status'] == 'success' && res['usuario'] is Map) {
      _mostrarMensaje((res['mensaje'] ?? '¡Cuenta médica activada!').toString());
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => RoleRouter(usuario: res['usuario'] as Map),
        ),
        (route) => false,
      );
    } else {
      _mostrarMensaje((res['mensaje'] ?? 'No se pudo completar el registro.').toString(), esError: true);
    }
  }

  Future<void> _seleccionarFechaNacimiento() async {
    final hoy = DateTime.now();
    final elegida = await showDatePicker(
      context: context,
      initialDate: DateTime(hoy.year - 32, hoy.month, hoy.day),
      firstDate: DateTime(1940),
      lastDate: DateTime(hoy.year - 20, 12, 31),
    );
    if (elegida != null) {
      final y = elegida.year.toString().padLeft(4, '0');
      final m = elegida.month.toString().padLeft(2, '0');
      final d = elegida.day.toString().padLeft(2, '0');
      setState(() => _fechaNacCtrl.text = '$y-$m-$d');
    }
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final esVenezuela = _paisSeleccionado == 'Venezuela';

    return Scaffold(
      backgroundColor: const Color(0xFFF3F6F9),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 660),
              child: Card(
                elevation: 3,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(Icons.medical_services_rounded, color: primary, size: 28),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Registro de Médicos',
                                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                                ),
                                Text(
                                  'GinevApp • Prueba gratuita de 30 días incluida',
                                  style: TextStyle(fontSize: 13, color: Colors.black54),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      _construirIndicadorPasos(primary),
                      const SizedBox(height: 24),
                      if (_pasoActual == 0) _construirPaso1Sacs(primary, esVenezuela),
                      if (_pasoActual == 1) _construirPaso2Datos(primary),
                      if (_pasoActual == 2) _construirPaso3Suscripcion(primary),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _construirIndicadorPasos(Color primary) {
    final titulos = ['1. Validación', '2. Perfil Médico', '3. Plan Básico'];
    return Row(
      children: List.generate(titulos.length, (i) {
        final activo = i <= _pasoActual;
        return Expanded(
          child: Container(
            margin: EdgeInsets.only(right: i < 2 ? 8 : 0),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
            decoration: BoxDecoration(
              color: activo ? primary : Colors.grey.shade200,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              titulos[i],
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: activo ? Colors.white : Colors.black54,
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _construirPaso1Sacs(Color primary, bool esVenezuela) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Verificación de Credenciales Profesionales',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        const Text(
          'Validaremos tu documento de identidad automáticamente para proteger tu cuenta y acreditar tu perfil médico.',
          style: TextStyle(fontSize: 13, color: Colors.black54),
        ),
        const SizedBox(height: 18),
        DropdownButtonFormField<String>(
          value: _paisSeleccionado,
          decoration: const InputDecoration(
            labelText: 'País de ejercicio médico',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.public),
          ),
          items: _paises
              .map<DropdownMenuItem<String>>(
                (p) => DropdownMenuItem<String>(value: p.toString(), child: Text(p.toString())),
              )
              .toList(),
          onChanged: (val) {
            if (val != null) {
              setState(() {
                _paisSeleccionado = val;
                _tipoIdentificacion = val == 'Venezuela' ? 'V' : 'P';
                _codigoPaisWa = val == 'Venezuela' ? '58' : _codigoPaisWa;
              });
            }
          },
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            SizedBox(
              width: 110,
              child: DropdownButtonFormField<String>(
                value: _tipoIdentificacion,
                decoration: const InputDecoration(
                  labelText: 'Tipo',
                  border: OutlineInputBorder(),
                ),
                items: (esVenezuela ? ['V', 'E'] : ['P', 'DNI', 'CC', 'CE'])
                    .map<DropdownMenuItem<String>>(
                      (t) => DropdownMenuItem<String>(value: t, child: Text(t)),
                    )
                    .toList(),
                onChanged: (val) {
                  if (val != null) setState(() => _tipoIdentificacion = val);
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _cedulaCtrl,
                keyboardType: esVenezuela ? TextInputType.number : TextInputType.text,
                decoration: InputDecoration(
                  labelText: esVenezuela ? 'Cédula de Identidad' : 'Documento de Identidad',
                  hintText: esVenezuela ? 'Ej. 13720831' : 'Número de documento',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.badge_outlined),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 48,
          child: ElevatedButton.icon(
            onPressed: _cargando ? null : _validarIdentidadSacs,
            style: ElevatedButton.styleFrom(
              backgroundColor: primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            icon: _cargando
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.verified_user_outlined),
            label: Text(
              _cargando
                  ? 'Validando acreditación...'
                  : (esVenezuela ? 'Validar en SACS y Continuar' : 'Continuar'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ],
    );
  }

  Widget _construirPaso2Datos(Color primary) {
    final listaEspecialidades = _especialidadesCatalogo.isNotEmpty
        ? _especialidadesCatalogo
        : [
            'Ginecología y Obstetricia',
            'Medicina General',
            'Medicina Interna',
            'Pediatría',
            'Cardiología',
            'Dermatología',
            'Endocrinología',
            'Gastroenterología',
            'Mastología',
            'Urología',
          ];

    final waPreview = _whatsappCtrl.text.trim().isNotEmpty
        ? _normalizarWhatsappPreview(_codigoPaisWa, _whatsappCtrl.text.trim())
        : '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_sacsVerificado)
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.green.shade300),
            ),
            child: Row(
              children: [
                Icon(Icons.check_circle, color: Colors.green.shade700),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Profesional Verificado y Acreditado',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: _nombreCtrl,
                decoration: const InputDecoration(
                  labelText: 'Primer Nombre *',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _segundoNombreCtrl,
                decoration: const InputDecoration(
                  labelText: 'Segundo Nombre',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: _apellidoCtrl,
                decoration: const InputDecoration(
                  labelText: 'Primer Apellido *',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _segundoApellidoCtrl,
                decoration: const InputDecoration(
                  labelText: 'Segundo Apellido',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                value: _sexoSeleccionado,
                decoration: const InputDecoration(
                  labelText: 'Género (Dr./Dra.) *',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'Femenino', child: Text('Femenino (Dra.)')),
                  DropdownMenuItem(value: 'Masculino', child: Text('Masculino (Dr.)')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _sexoSeleccionado = v);
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _fechaNacCtrl,
                readOnly: true,
                onTap: _seleccionarFechaNacimiento,
                decoration: const InputDecoration(
                  labelText: 'Fecha Nacimiento',
                  border: OutlineInputBorder(),
                  suffixIcon: Icon(Icons.calendar_today, size: 18),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _ocupacionCtrl,
          decoration: const InputDecoration(
            labelText: 'Profesión/Ocupación *',
            hintText: 'Ej. Médico(a) Cirujano(a)',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: _especialidadSeleccionada,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Especialidad *',
            border: OutlineInputBorder(),
          ),
          items: listaEspecialidades
              .map<DropdownMenuItem<String>>(
                (e) => DropdownMenuItem<String>(value: e.toString(), child: Text(e.toString())),
              )
              .toList(),
          onChanged: (val) {
            setState(() => _especialidadSeleccionada = val);
          },
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: _universidadSeleccionada,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Universidad de Egreso',
            border: OutlineInputBorder(),
          ),
          items: _universidadesVenezuela
              .map<DropdownMenuItem<String>>(
                (u) => DropdownMenuItem<String>(
                  value: u.toString(),
                  child: Text(u.toString(), overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: (val) {
            setState(() => _universidadSeleccionada = val);
          },
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: _mppsCtrl,
                readOnly: _sacsVerificado && _mppsCtrl.text.trim().isNotEmpty,
                decoration: const InputDecoration(
                  labelText: 'Matrícula MPPS *',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _cmmCtrl,
                decoration: const InputDecoration(
                  labelText: 'Colegio de Médicos',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: _rifCtrl,
                decoration: const InputDecoration(
                  labelText: 'RIF (Opcional)',
                  hintText: 'V-12345678-0',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Correo Electrónico',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.email_outlined),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        const Text(
          'Verificación de WhatsApp (Acceso al Sistema) *',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            SizedBox(
              width: 170,
              child: DropdownButtonFormField<String>(
                value: _codigoPaisWa,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'País / Prefijo',
                  border: OutlineInputBorder(),
                ),
                items: _codigosWaCompletos
                    .map<DropdownMenuItem<String>>(
                      (c) => DropdownMenuItem<String>(
                        value: c['cod'].toString(),
                        child: Text(c['pais'].toString(), overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _codigoPaisWa = v);
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextFormField(
                controller: _whatsappCtrl,
                keyboardType: TextInputType.phone,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Número WhatsApp *',
                  hintText: '4126543211',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 54,
              child: ElevatedButton(
                onPressed: _cargando ? null : _enviarCodigoOtp,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF15803D),
                  foregroundColor: Colors.white,
                ),
                child: Text(_otpEnviado ? 'Reenviar' : 'Enviar OTP'),
              ),
            ),
          ],
        ),
        if (waPreview.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Formato normalizado de registro: $waPreview',
              style: const TextStyle(fontSize: 11, color: Colors.black54),
            ),
          ),
        if (_otpEnviado) ...[
          const SizedBox(height: 12),
          TextFormField(
            controller: _otpCtrl,
            keyboardType: TextInputType.number,
            maxLength: 6,
            decoration: const InputDecoration(
              labelText: 'Código OTP recibido en WhatsApp *',
              hintText: '6 dígitos',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.lock_clock_outlined),
            ),
          ),
        ],
        const SizedBox(height: 18),
        Row(
          children: [
            TextButton.icon(
              onPressed: () => setState(() => _pasoActual = 0),
              icon: const Icon(Icons.arrow_back),
              label: const Text('Atrás'),
            ),
            const Spacer(),
            ElevatedButton.icon(
              onPressed: _avanzarAPasoSuscripcion,
              style: ElevatedButton.styleFrom(
                backgroundColor: primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              ),
              icon: const Icon(Icons.arrow_forward),
              label: const Text('Continuar a Suscripción'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _construirPaso3Suscripcion(Color primary) {
    final venceTrial = DateTime.now().add(const Duration(days: 30));
    final fechaVencStr =
        '${venceTrial.day.toString().padLeft(2, '0')}/${venceTrial.month.toString().padLeft(2, '0')}/${venceTrial.year}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [primary.withValues(alpha: 0.12), Colors.teal.shade50],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: primary, width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'PLAN BÁSICO',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.green.shade700,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      '30 DÍAS GRATIS',
                      style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '\$0.00',
                    style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: Color(0xFF0F766E)),
                  ),
                  SizedBox(width: 8),
                  Padding(
                    padding: EdgeInsets.only(bottom: 6),
                    child: Text(
                      'hoy • Luego \$25.00 USD / 30 días',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.black87),
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),
              const Text('• Agenda médica ilimitada y sala de espera con código QR'),
              const SizedBox(height: 4),
              const Text('• Historias clínicas digitales, informes PDF y firma digital'),
              const SizedBox(height: 4),
              const Text('• BioLink público personalizado para captación de pacientes'),
              const SizedBox(height: 4),
              const Text('• Control financiero dual USD / Bs sincronizado con tasa BCV'),
              const SizedBox(height: 12),
              Text(
                'Tu período de prueba gratuita vence el $fechaVencStr.',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.black54),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            TextButton.icon(
              onPressed: _cargando ? null : () => setState(() => _pasoActual = 1),
              icon: const Icon(Icons.arrow_back),
              label: const Text('Atrás'),
            ),
            const Spacer(),
            ElevatedButton.icon(
              onPressed: _cargando ? null : _finalizarYActivarTrial,
              style: ElevatedButton.styleFrom(
                backgroundColor: primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: _cargando
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.rocket_launch_outlined),
              label: Text(
                _cargando ? 'Creando consultorio...' : 'Activar 30 Días Gratis',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
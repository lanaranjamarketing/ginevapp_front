import 'package:flutter/material.dart';
import '../core/api_service.dart';
import '../core/role_router.dart';

class RegistroMedicoScreen extends StatefulWidget {
  const RegistroMedicoScreen({super.key});

  @override
  State<RegistroMedicoScreen> createState() => _RegistroMedicoScreenState();
}

class _RegistroMedicoScreenState extends State<RegistroMedicoScreen> {
  int _pasoActual = 0; // 0: País y SACS | 1: Datos Consultorio y OTP | 2: Plan Básico 30 días gratis
  bool _cargando = false;
  bool _sacsVerificado = false;
  bool _modoContingenciaSacs = false;
  bool _otpEnviado = false;

  String _paisSeleccionado = 'Venezuela';
  String _tipoIdentificacion = 'V';
  String _sexoSeleccionado = 'Femenino';
  String _codigoPaisWa = '58';

  final _cedulaCtrl = TextEditingController();
  final _nombreCtrl = TextEditingController();
  final _apellidoCtrl = TextEditingController();
  final _fechaNacCtrl = TextEditingController();
  final _especialidadCtrl = TextEditingController();
  final _universidadCtrl = TextEditingController();
  final _mppsCtrl = TextEditingController();
  final _cmmCtrl = TextEditingController();
  final _rifCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _whatsappCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();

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
    'Otro',
  ];

  final List _codigosWa = [
    {'pais': 'VE (+58)', 'cod': '58'},
    {'pais': 'CO (+57)', 'cod': '57'},
    {'pais': 'ES (+34)', 'cod': '34'},
    {'pais': 'CL (+56)', 'cod': '56'},
    {'pais': 'AR (+54)', 'cod': '54'},
    {'pais': 'PE (+51)', 'cod': '51'},
    {'pais': 'EC (+593)', 'cod': '593'},
    {'pais': 'MX (+52)', 'cod': '52'},
    {'pais': 'PA (+507)', 'cod': '507'},
    {'pais': 'US (+1)', 'cod': '1'},
  ];

  @override
  void dispose() {
    _cedulaCtrl.dispose();
    _nombreCtrl.dispose();
    _apellidoCtrl.dispose();
    _fechaNacCtrl.dispose();
    _especialidadCtrl.dispose();
    _universidadCtrl.dispose();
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
    if (status == 'success' || status == 'warning') {
      final data = res['data'] is Map ? res['data'] as Map : {};
      setState(() {
        _sacsVerificado = res['sacs_verificado'] == true;
        _modoContingenciaSacs = res['contingencia'] == true;
        if ((data['nombre'] ?? '').toString().isNotEmpty) {
          _nombreCtrl.text = data['nombre'].toString();
        }
        if ((data['apellido'] ?? '').toString().isNotEmpty) {
          _apellidoCtrl.text = data['apellido'].toString();
        }
        if ((data['profesion'] ?? '').toString().isNotEmpty) {
          _especialidadCtrl.text = data['profesion'].toString();
        }
        if ((data['mpps'] ?? '').toString().isNotEmpty) {
          _mppsCtrl.text = data['mpps'].toString();
        }
        _pasoActual = 1;
      });
      _mostrarMensaje(
        (res['mensaje'] ?? 'Identidad verificada correctamente.').toString(),
        esError: status == 'warning',
      );
    } else {
      _mostrarMensaje(
        (res['mensaje'] ?? 'No se pudo validar el documento en el SACS.').toString(),
        esError: true,
      );
    }
  }

  Future<void> _enviarCodigoOtp() async {
    if (_whatsappCtrl.text.trim().length < 7) {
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
        _especialidadCtrl.text.trim().isEmpty ||
        _mppsCtrl.text.trim().isEmpty) {
      _mostrarMensaje('Completa Nombre, Apellido, Especialidad y Matrícula MPPS.', esError: true);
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
      'apellido': _apellidoCtrl.text.trim(),
      'sexo': _sexoSeleccionado,
      'fecha_nacimiento': _fechaNacCtrl.text.trim(),
      'especialidad': _especialidadCtrl.text.trim(),
      'universidad': _universidadCtrl.text.trim(),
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
              constraints: const BoxConstraints(maxWidth: 640),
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
                                  'Registro de Especialistas',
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
        Text(
          esVenezuela
              ? 'Validaremos tu cédula directamente ante el registro oficial del SACS (sistemas.sacs.gob.ve).'
              : 'Selecciona tu país e ingresa tu documento de identidad profesional.',
          style: const TextStyle(fontSize: 13, color: Colors.black54),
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
                  hintText: esVenezuela ? 'Ej. 15432198' : 'Número de documento',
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
                  ? 'Consultando registro...'
                  : (esVenezuela ? 'Validar en SACS y Continuar' : 'Continuar'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ],
    );
  }

  Widget _construirPaso2Datos(Color primary) {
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
                    'Profesional verificado en el portal oficial del SACS.',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        if (_modoContingenciaSacs)
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.amber.shade400),
            ),
            child: const Text(
              'El portal del SACS está temporalmente lento. Completa tu matrícula MPPS manualmente.',
              style: TextStyle(fontSize: 12),
            ),
          ),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: _nombreCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nombres *',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _apellidoCtrl,
                decoration: const InputDecoration(
                  labelText: 'Apellidos *',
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
          controller: _especialidadCtrl,
          decoration: const InputDecoration(
            labelText: 'Especialidad / Profesión *',
            hintText: 'Ej. Ginecología y Obstetricia',
            border: OutlineInputBorder(),
          ),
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
                controller: _universidadCtrl,
                decoration: const InputDecoration(
                  labelText: 'Universidad',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _emailCtrl,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: 'Correo Electrónico',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.email_outlined),
          ),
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
              width: 130,
              child: DropdownButtonFormField<String>(
                value: _codigoPaisWa,
                decoration: const InputDecoration(
                  labelText: 'País',
                  border: OutlineInputBorder(),
                ),
                items: _codigosWa
                    .map<DropdownMenuItem<String>>(
                      (c) => DropdownMenuItem<String>(
                        value: c['cod'].toString(),
                        child: Text(c['pais'].toString()),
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
                decoration: const InputDecoration(
                  labelText: 'Número WhatsApp *',
                  hintText: '4121234567',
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
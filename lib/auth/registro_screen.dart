import 'package:flutter/material.dart';
import '../core/api_service.dart';
import '../core/role_router.dart';

class RegistroScreen extends StatefulWidget {
  const RegistroScreen({super.key});

  @override
  State<RegistroScreen> createState() => _RegistroScreenState();
}

class _RegistroScreenState extends State<RegistroScreen> {
  int _pasoActual = 1;
  bool _cargando = false;

  // Paso 1: Identificación y WhatsApp
  String _tipoId = 'V';
  final _cedulaCtrl = TextEditingController();
  String _prefijoPais = '58';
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

  final List _paises = [
    {'bandera': '🇻🇪', 'nombre': 'Venezuela (+58)', 'codigo': '58'},
    {'bandera': '🇨🇴', 'nombre': 'Colombia (+57)', 'codigo': '57'},
    {'bandera': '🇺🇸', 'nombre': 'EE.UU. / Canadá (+1)', 'codigo': '1'},
    {'bandera': '🇪🇸', 'nombre': 'España (+34)', 'codigo': '34'},
    {'bandera': '🇦🇷', 'nombre': 'Argentina (+54)', 'codigo': '54'},
    {'bandera': '🇨🇱', 'nombre': 'Chile (+56)', 'codigo': '56'},
    {'bandera': '🇵🇪', 'nombre': 'Perú (+51)', 'codigo': '51'},
    {'bandera': '🇪🇨', 'nombre': 'Ecuador (+593)', 'codigo': '593'},
    {'bandera': '🇵🇦', 'nombre': 'Panamá (+507)', 'codigo': '507'},
    {'bandera': '🇲🇽', 'nombre': 'México (+52)', 'codigo': '52'},
  ];

  String get _whatsappCompleto {
    final limpio = _telefonoCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
    final sinCeroInicial = limpio.startsWith('0') ? limpio.substring(1) : limpio;
    return '$_prefijoPais$sinCeroInicial';
  }

  void _avanzarAPaso2() {
    if (_cedulaCtrl.text.trim().isEmpty || _telefonoCtrl.text.trim().isEmpty) {
      _mostrarAlerta('Complete su número de identificación y WhatsApp', esError: true);
      return;
    }
    setState(() => _pasoActual = 2);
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
    final res = await ApiService.registroEnviarOtp(_cedulaCtrl.text, _whatsappCompleto);
    setState(() => _cargando = false);

    if (res['status'] == 'success') {
      setState(() => _pasoActual = 3);
      _mostrarAlerta(res['mensaje'] ?? 'Revise su WhatsApp para ver el código');
    } else {
      _mostrarAlerta(res['mensaje'] ?? 'No se pudo procesar el registro', esError: true);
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
    final seleccionada = await showDatePicker(
      context: context,
      initialDate: DateTime(1995, 1, 1),
      firstDate: DateTime(1920),
      lastDate: DateTime.now(),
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
        backgroundColor: esError ? Colors.red.shade700 : const Color(0xFF008080),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const turquesa = Color(0xFF008080);

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F8),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: const Color(0xFF1E293B),
        title: const Text('Registro de Paciente', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 450),
            child: Card(
              elevation: 4,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _indicadorPaso(1, 'Identidad'),
                        _lineaPaso(_pasoActual >= 2),
                        _indicadorPaso(2, 'Datos'),
                        _lineaPaso(_pasoActual >= 3),
                        _indicadorPaso(3, 'WhatsApp'),
                      ],
                    ),
                    const SizedBox(height: 24),
                    if (_pasoActual == 1) _construirPaso1(turquesa),
                    if (_pasoActual == 2) _construirPaso2(turquesa),
                    if (_pasoActual == 3) _construirPaso3(turquesa),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _indicadorPaso(int numero, String titulo) {
    const turquesa = Color(0xFF008080);
    final activo = _pasoActual >= numero;
    return Column(
      children: [
        CircleAvatar(
          radius: 16,
          backgroundColor: activo ? turquesa : Colors.grey.shade300,
          child: Text('$numero', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
        ),
        const SizedBox(height: 4),
        Text(titulo, style: TextStyle(fontSize: 11, color: activo ? turquesa : Colors.grey)),
      ],
    );
  }

  Widget _lineaPaso(bool activo) {
    return Container(
      width: 36,
      height: 2,
      margin: const EdgeInsets.only(bottom: 16, left: 6, right: 6),
      color: activo ? const Color(0xFF008080) : Colors.grey.shade300,
    );
  }

  Widget _construirPaso1(Color turquesa) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Paso 1: Identificación Única', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          initialValue: _tipoId,
          decoration: InputDecoration(
            labelText: 'Tipo de Identificación',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
          items: const [
            DropdownMenuItem(value: 'V', child: Text('Venezolano (V)')),
            DropdownMenuItem(value: 'E', child: Text('Extranjero (E)')),
            DropdownMenuItem(value: 'P', child: Text('Pasaporte (P)')),
            DropdownMenuItem(value: 'J', child: Text('Jurídico / RIF (J)')),
          ],
          onChanged: (v) => setState(() => _tipoId = v ?? 'V'),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _cedulaCtrl,
          decoration: InputDecoration(
            labelText: 'Número de Identificación',
            hintText: 'Cédula, Pasaporte o Licencia',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          initialValue: _prefijoPais,
          decoration: InputDecoration(
            labelText: 'País / Código de Área',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
          items: _paises
              .map((p) => DropdownMenuItem<String>(
                    value: p['codigo'],
                    child: Text('${p['bandera']} ${p['nombre']}'),
                  ))
              .toList(),
          onChanged: (v) => setState(() => _prefijoPais = v ?? '58'),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _telefonoCtrl,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: 'Número de WhatsApp',
            hintText: 'Ej: 4121234567',
            prefixText: '+$_prefijoPais ',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        const SizedBox(height: 22),
        SizedBox(
          height: 48,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: turquesa,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _avanzarAPaso2,
            child: const Text('Siguiente', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          ),
        ),
      ],
    );
  }

  Widget _construirPaso2(Color turquesa) {
    final textoFecha = _fechaNacimiento == null
        ? 'Seleccionar fecha de nacimiento'
        : '${_fechaNacimiento!.day.toString().padLeft(2, '0')}/${_fechaNacimiento!.month.toString().padLeft(2, '0')}/${_fechaNacimiento!.year}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Paso 2: Datos Personales', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _nombreCtrl,
                decoration: InputDecoration(
                  labelText: 'Primer Nombre *',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _segundoNombreCtrl,
                decoration: InputDecoration(
                  labelText: 'Segundo Nombre',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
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
                decoration: InputDecoration(
                  labelText: 'Primer Apellido *',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _segundoApellidoCtrl,
                decoration: InputDecoration(
                  labelText: 'Segundo Apellido',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _sexo,
          decoration: InputDecoration(
            labelText: 'Sexo *',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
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
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: 'Fecha de Nacimiento *',
              suffixIcon: const Icon(Icons.calendar_today, size: 20),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Text(textoFecha),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _emailCtrl,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            labelText: 'Correo Electrónico *',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _cargando ? null : () => setState(() => _pasoActual = 1),
                child: const Text('Anterior'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: turquesa,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _cargando ? null : _enviarCodigoRegistro,
                child: _cargando
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Text('Registrarse', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _construirPaso3(Color turquesa) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: turquesa.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            'Por favor, revise su WhatsApp (+$_whatsappCompleto). Le hemos enviado un código de confirmación de 6 dígitos.',
            style: TextStyle(color: turquesa, fontWeight: FontWeight.w600, fontSize: 13),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _codigoOtpCtrl,
          keyboardType: TextInputType.number,
          maxLength: 6,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 24, letterSpacing: 8, fontWeight: FontWeight.bold),
          decoration: InputDecoration(
            labelText: 'Código de Confirmación',
            counterText: '',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 48,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: turquesa,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _cargando ? null : _completarRegistro,
            child: _cargando
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                  )
                : const Text('Ingresar al Sistema', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          ),
        ),
      ],
    );
  }
}
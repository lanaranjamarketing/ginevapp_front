import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/api_service.dart';
import '../core/theme_service.dart';

class BiolinkPresupuestoWidget extends StatefulWidget {
  final int medicoId;
  final List servicios;
  final Function onMostrarSnack;

  const BiolinkPresupuestoWidget({
    super.key,
    required this.medicoId,
    required this.servicios,
    required this.onMostrarSnack,
  });

  @override
  State createState() => _BiolinkPresupuestoWidgetState();
}

class _BiolinkPresupuestoWidgetState extends State<BiolinkPresupuestoWidget> {
  static const List _kPaisesWhatsapp = [
    {'pais': 'Venezuela', 'bandera': '🇻🇪', 'codigo': '58', 'etiqueta': '+58'},
    {'pais': 'Colombia', 'bandera': '🇨🇴', 'codigo': '57', 'etiqueta': '+57'},
    {'pais': 'Estados Unidos', 'bandera': '🇺🇸', 'codigo': '1', 'etiqueta': '+1'},
    {'pais': 'España', 'bandera': '🇪🇸', 'codigo': '34', 'etiqueta': '+34'},
    {'pais': 'México', 'bandera': '🇲🇽', 'codigo': '52', 'etiqueta': '+52'},
    {'pais': 'Panamá', 'bandera': '🇵🇦', 'codigo': '507', 'etiqueta': '+507'},
    {'pais': 'Chile', 'bandera': '🇨🇱', 'codigo': '56', 'etiqueta': '+56'},
    {'pais': 'Perú', 'bandera': '🇵🇪', 'codigo': '51', 'etiqueta': '+51'},
    {'pais': 'Argentina', 'bandera': '🇦🇷', 'codigo': '54', 'etiqueta': '+54'},
    {'pais': 'Ecuador', 'bandera': '🇪🇨', 'codigo': '593', 'etiqueta': '+593'},
    {'pais': 'Brasil', 'bandera': '🇧🇷', 'codigo': '55', 'etiqueta': '+55'},
    {'pais': 'República Dominicana', 'bandera': '🇩🇴', 'codigo': '1809', 'etiqueta': '+1809'},
  ];

  static const List _kPaisesDireccion = [
    'Venezuela',
    'Colombia',
    'Estados Unidos',
    'España',
    'México',
    'Panamá',
    'Chile',
    'Perú',
    'Argentina',
    'Ecuador',
    'Brasil',
    'República Dominicana',
    'Canadá',
    'Uruguay',
    'Bolivia',
    'Paraguay',
    'Costa Rica',
    'Otro',
  ];

  String _codigoPaisSel = '58';
  String _tipoDocSel = 'V';
  final _cedulaCtrl = TextEditingController();
  final _whatsappCtrl = TextEditingController();
  final _nombreCtrl = TextEditingController();
  final _segundoNombreCtrl = TextEditingController();
  final _apellidoCtrl = TextEditingController();
  final _segundoApellidoCtrl = TextEditingController();
  final _fnacCtrl = TextEditingController();
  int? _edadExistente;
  String _sexoSel = 'Femenino';
  final _correoCtrl = TextEditingController();
  String _paisDireccionSel = 'Venezuela';
  final _estadoCtrl = TextEditingController();
  final _direccionCtrl = TextEditingController();
  final _motivoCtrl = TextEditingController();

  bool _verificandoPaciente = false;
  bool _pacienteExistente = false;
  int? _pacienteId;

  // 1: Doc+WA, 2: Registro, 3: Servicios Contado, 4: Confirmar/PDF
  int _pasoPresupuesto = 1;
  final List _serviciosPresupuestoIds = [];
  bool _enviandoPresupuesto = false;
  String? _pdfPresupuestoUrl;
  int? _presupuestoGeneradoId;

  @override
  void dispose() {
    _cedulaCtrl.dispose();
    _whatsappCtrl.dispose();
    _nombreCtrl.dispose();
    _segundoNombreCtrl.dispose();
    _apellidoCtrl.dispose();
    _segundoApellidoCtrl.dispose();
    _fnacCtrl.dispose();
    _correoCtrl.dispose();
    _estadoCtrl.dispose();
    _direccionCtrl.dispose();
    _motivoCtrl.dispose();
    super.dispose();
  }

  void _notificar(String mensaje, {bool esError = false}) {
    widget.onMostrarSnack(mensaje, esError: esError);
  }

  int? _calcularEdadDesdeFecha(String fechaIso) {
    final texto = fechaIso.trim();
    if (texto.length < 10) return null;
    final nac = DateTime.tryParse(texto.substring(0, 10));
    if (nac == null) return null;
    final hoy = DateTime.now();
    int edad = hoy.year - nac.year;
    if (hoy.month < nac.month || (hoy.month == nac.month && hoy.day < nac.day)) {
      edad--;
    }
    return edad >= 0 ? edad : null;
  }

  List get _serviciosDeContado {
    return widget.servicios.where((srv) {
      if (srv is! Map) return false;
      final rawFin = srv['permite_financiamiento'];
      final permiteFin = rawFin == true ||
          rawFin == 1 ||
          rawFin?.toString() == '1' ||
          rawFin?.toString().toLowerCase() == 'true';
      final cuotas = int.tryParse((srv['cantidad_cuotas'] ?? srv['cuotas'] ?? '1').toString()) ?? 1;
      return !permiteFin && cuotas <= 1;
    }).toList();
  }

  String _normalizarWhatsapp(String input, {String? codigoPais}) {
    final prefijo = (codigoPais ?? _codigoPaisSel).replaceAll(RegExp(r'\D'), '');
    var digitos = input.replaceAll(RegExp(r'\D'), '');
    if (digitos.isEmpty) return '';

    if (prefijo.isNotEmpty && digitos.startsWith(prefijo) && digitos.length > prefijo.length + 6) {
      digitos = digitos.substring(prefijo.length);
    }
    if (digitos.startsWith('0')) {
      digitos = digitos.replaceFirst(RegExp(r'^0+'), '');
    }
    if (prefijo.isEmpty) return digitos;
    if (digitos.startsWith(prefijo)) return digitos;
    return '$prefijo$digitos';
  }

  String _soloDigitosDocumento(String raw) {
    return raw.trim().replaceAll(RegExp(r'\D'), '');
  }

  bool _coincidePacienteConEntrada(Map pac, String docIngresado, String waNormalizado) {
    if (pac.isEmpty) return false;
    final docBd = _soloDigitosDocumento((pac['cedula'] ?? pac['documento'] ?? '').toString());
    final waBd = _normalizarWhatsapp(
      (pac['whatsapp'] ?? pac['telefono'] ?? '').toString(),
      codigoPais: '',
    );
    return docBd.isNotEmpty &&
        waBd.isNotEmpty &&
        docBd == docIngresado &&
        waBd == waNormalizado;
  }

  Future _verificarPacientePaso1() async {
    final docLimpio = _soloDigitosDocumento(_cedulaCtrl.text);
    final waNormalizado = _normalizarWhatsapp(_whatsappCtrl.text);

    if (docLimpio.length < 5) {
      _notificar('Ingresa un número de documento válido.', esError: true);
      return;
    }
    if (waNormalizado.length < 10) {
      _notificar('Ingresa un número de WhatsApp válido.', esError: true);
      return;
    }

    setState(() => _verificandoPaciente = true);
    final res = await ApiService.verificarPacienteWhatsappBiolink(
      medicoId: widget.medicoId,
      whatsappNormalizado: waNormalizado,
    );
    if (!mounted) return;

    Map pac = {};
    if (res is Map && (res['status'] == 'success' || res['encontrado'] == true)) {
      pac = res['paciente'] is Map
          ? res['paciente'] as Map
          : (res['data'] is Map ? res['data'] as Map : {});
    }

    final coincideAmbos = _coincidePacienteConEntrada(pac, docLimpio, waNormalizado);

    setState(() {
      _verificandoPaciente = false;

      if (coincideAmbos) {
        _pacienteExistente = true;
        _pacienteId = int.tryParse((pac['id'] ?? pac['user_id'] ?? '').toString());
        final td = (pac['tipo_identificacion'] ?? 'V').toString();
        if (td == 'V' || td == 'E' || td == 'J' || td == 'P') _tipoDocSel = td;
        _nombreCtrl.text = (pac['nombre'] ?? '').toString();
        _segundoNombreCtrl.text = (pac['segundo_nombre'] ?? '').toString();
        _apellidoCtrl.text = (pac['apellido'] ?? '').toString();
        _segundoApellidoCtrl.text = (pac['segundo_apellido'] ?? '').toString();
        final fnacRaw = (pac['fecha_nacimiento'] ?? '').toString().trim();
        _fnacCtrl.text = fnacRaw.length >= 10 ? fnacRaw.substring(0, 10) : fnacRaw;
        _edadExistente = _calcularEdadDesdeFecha(_fnacCtrl.text) ??
            int.tryParse((pac['edad'] ?? '').toString());
        final sx = (pac['sexo'] ?? 'Femenino').toString();
        if (sx == 'Femenino' || sx == 'Masculino' || sx == 'Otro') _sexoSel = sx;
        _correoCtrl.text = (pac['email'] ?? pac['correo'] ?? '').toString();
        final paisBd = (pac['pais'] ?? '').toString().trim();
        if (paisBd.isNotEmpty && _kPaisesDireccion.contains(paisBd)) {
          _paisDireccionSel = paisBd;
        }
        _estadoCtrl.text = (pac['estado'] ?? '').toString();
        _direccionCtrl.text = (pac['direccion'] ?? pac['direccion_detalle'] ?? '').toString();
        _pasoPresupuesto = 3;
      } else {
        _pacienteExistente = false;
        _pacienteId = null;
        _nombreCtrl.clear();
        _segundoNombreCtrl.clear();
        _apellidoCtrl.clear();
        _segundoApellidoCtrl.clear();
        _fnacCtrl.clear();
        _edadExistente = null;
        _correoCtrl.clear();
        _paisDireccionSel = 'Venezuela';
        _estadoCtrl.clear();
        _direccionCtrl.clear();
        _pasoPresupuesto = 2;
      }
    });
  }

  Future _seleccionarFechaNacimiento() async {
    final ahora = DateTime.now();
    DateTime inicial = DateTime(ahora.year - 28, ahora.month, ahora.day);
    if (_fnacCtrl.text.trim().length >= 10) {
      final parsed = DateTime.tryParse(_fnacCtrl.text.trim().substring(0, 10));
      if (parsed != null) inicial = parsed;
    }

    final elegida = await showDatePicker(
      context: context,
      initialDate: inicial,
      firstDate: DateTime(1920),
      lastDate: ahora,
    );
    if (elegida != null && mounted) {
      final iso =
          '${elegida.year.toString().padLeft(4, '0')}-${elegida.month.toString().padLeft(2, '0')}-${elegida.day.toString().padLeft(2, '0')}';
      setState(() {
        _fnacCtrl.text = iso;
        _edadExistente = _calcularEdadDesdeFecha(iso);
      });
    }
  }

  bool _validarPaso2YAvanzar() {
    if (_nombreCtrl.text.trim().isEmpty) {
      _notificar('Por favor, ingresa tu primer nombre.', esError: true);
      return false;
    }
    if (_apellidoCtrl.text.trim().isEmpty) {
      _notificar('Por favor, ingresa tu primer apellido.', esError: true);
      return false;
    }
    if (_fnacCtrl.text.trim().isEmpty) {
      _notificar('Por favor, llene su fecha de nacimiento.', esError: true);
      return false;
    }
    final edadCalc = _calcularEdadDesdeFecha(_fnacCtrl.text.trim());
    if (edadCalc == null || edadCalc < 0 || edadCalc > 120) {
      _notificar('Por favor, selecciona una fecha de nacimiento válida.', esError: true);
      return false;
    }
    _edadExistente = edadCalc;

    final correo = _correoCtrl.text.trim();
    final correoValido = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(correo);
    if (correo.isEmpty || !correoValido) {
      _notificar('Por favor, ingresa un correo electrónico válido.', esError: true);
      return false;
    }
    if (_estadoCtrl.text.trim().isEmpty) {
      _notificar('Por favor, ingresa tu estado o provincia.', esError: true);
      return false;
    }
    if (_direccionCtrl.text.trim().isEmpty) {
      _notificar('Por favor, ingresa tu dirección completa.', esError: true);
      return false;
    }
    return true;
  }

  Future _guardarYGenerarPresupuestoPdf() async {
    if (_nombreCtrl.text.trim().isEmpty || _apellidoCtrl.text.trim().isEmpty) {
      _notificar('Completa los datos del paciente.', esError: true);
      return;
    }
    if (_serviciosPresupuestoIds.isEmpty) {
      _notificar('Selecciona al menos un servicio de contado.', esError: true);
      return;
    }

    final fnacLimpia = _fnacCtrl.text.trim();
    final edadCalculadaFinal = _calcularEdadDesdeFecha(fnacLimpia) ?? _edadExistente;

    setState(() => _enviandoPresupuesto = true);
    final res = await ApiService.solicitarPresupuestoBiolink({
      'medico_id': widget.medicoId,
      'paciente_id': _pacienteId,
      'tipo_identificacion': _tipoDocSel,
      'cedula': _soloDigitosDocumento(_cedulaCtrl.text),
      'whatsapp': _normalizarWhatsapp(_whatsappCtrl.text),
      'nombre': _nombreCtrl.text.trim(),
      'segundo_nombre': _segundoNombreCtrl.text.trim(),
      'apellido': _apellidoCtrl.text.trim(),
      'segundo_apellido': _segundoApellidoCtrl.text.trim(),
      'fecha_nacimiento': fnacLimpia,
      'edad': edadCalculadaFinal,
      'edad_paciente': edadCalculadaFinal,
      'sexo': _sexoSel,
      'email': _correoCtrl.text.trim(),
      'pais': _paisDireccionSel,
      'estado': _estadoCtrl.text.trim(),
      'direccion': _direccionCtrl.text.trim(),
      'direccion_detalle': _direccionCtrl.text.trim(),
      'servicios_ids': _serviciosPresupuestoIds,
      'observaciones': _motivoCtrl.text.trim(),
    });

    if (!mounted) return;
    setState(() => _enviandoPresupuesto = false);

    if (res is Map && (res['status'] == 'success' || res['ok'] == true)) {
      final presId = int.tryParse((res['presupuesto_id'] ?? '0').toString()) ?? 0;
      final urlDesdeApi = (res['pdf_url'] ?? res['url_pdf'] ?? '').toString().trim();
      final pdfUrl = urlDesdeApi.isNotEmpty
          ? urlDesdeApi
          : '${ApiService.baseUrl}/presupuestos/pdf?id=$presId';

      setState(() {
        _presupuestoGeneradoId = presId;
        _pdfPresupuestoUrl = pdfUrl;
      });

      _notificar('¡Presupuesto #$presId guardado! Abriendo PDF...');
      await launchUrl(Uri.parse(pdfUrl), mode: LaunchMode.externalApplication);
    } else {
      _notificar(
        (res is Map ? res['mensaje'] : null)?.toString() ?? 'Error al generar el presupuesto.',
        esError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final serviciosContado = _serviciosDeContado;
    final waFormateado = _normalizarWhatsapp(_whatsappCtrl.text);
    final edadCalculadaActual = _calcularEdadDesdeFecha(_fnacCtrl.text);

    double totalSeleccionadoUsd = 0.0;
    for (final srv in serviciosContado) {
      final id = int.tryParse((srv['id'] ?? '0').toString()) ?? 0;
      if (_serviciosPresupuestoIds.contains(id)) {
        totalSeleccionadoUsd +=
            double.tryParse((srv['precio_usd'] ?? srv['precio'] ?? '0').toString()) ?? 0.0;
      }
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _chipPasoPresupuesto(tema, 1, 'Identificación'),
              const SizedBox(width: 4),
              _chipPasoPresupuesto(tema, 2, 'Registro'),
              const SizedBox(width: 4),
              _chipPasoPresupuesto(tema, 3, 'Servicios'),
              const SizedBox(width: 4),
              _chipPasoPresupuesto(tema, 4, 'PDF'),
            ],
          ),
          const Divider(height: 22),

          if (_pasoPresupuesto == 1) ...[
            Text(
              'Paso 1: Documento y WhatsApp',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: tema.textPrimary),
            ),
            const SizedBox(height: 4),
            Text(
              'Ingresa tu documento y WhatsApp. Ambos deben coincidir con un paciente registrado para continuar.',
              style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                SizedBox(
                  width: 85,
                  child: DropdownButtonFormField<String>(
                    value: _tipoDocSel,
                    decoration: InputDecoration(
                      labelText: 'Doc.',
                      filled: true,
                      fillColor: tema.surface,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    items: const ['V', 'E', 'P', 'J']
                        .map((t) => DropdownMenuItem<String>(value: t, child: Text(t)))
                        .toList(),
                    onChanged: (v) => setState(() => _tipoDocSel = (v ?? 'V').toString()),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _cedulaCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: 'Número de Documento *',
                      hintText: '123456789',
                      filled: true,
                      fillColor: tema.surface,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                SizedBox(
                  width: 122,
                  child: DropdownButtonFormField<String>(
                    value: _codigoPaisSel,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'País',
                      filled: true,
                      fillColor: tema.surface,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    items: _kPaisesWhatsapp.map((p) {
                      final mapa = p as Map;
                      return DropdownMenuItem<String>(
                        value: mapa['codigo'].toString(),
                        child: Text(
                          '${mapa['bandera']} ${mapa['etiqueta']}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13),
                        ),
                      );
                    }).toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _codigoPaisSel = v);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _whatsappCtrl,
                    keyboardType: TextInputType.phone,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: 'WhatsApp *',
                      hintText: _codigoPaisSel == '58' ? '04143709071' : '3211230101',
                      filled: true,
                      fillColor: tema.surface,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
              ],
            ),
            if (waFormateado.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Se registrará/buscará como: $waFormateado',
                style: TextStyle(fontSize: 11.5, color: tema.textSecondary),
              ),
            ],
            const SizedBox(height: 14),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: tema.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: _verificandoPaciente ? null : _verificarPacientePaso1,
              icon: _verificandoPaciente
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.arrow_forward_rounded, size: 19),
              label: Text(
                _verificandoPaciente ? 'Verificando...' : 'Continuar',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ),
          ],

          if (_pasoPresupuesto == 2) ...[
            Text(
              'Paso 2: Completa tu Registro',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: tema.textPrimary),
            ),
            const SizedBox(height: 4),
            Text(
              'No encontramos un paciente donde coincidan $_tipoDocSel-${_soloDigitosDocumento(_cedulaCtrl.text)} y $waFormateado. Completa tus datos:',
              style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _nombreCtrl,
                    decoration: InputDecoration(
                      labelText: 'Primer Nombre *',
                      filled: true,
                      fillColor: tema.surface,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _segundoNombreCtrl,
                    decoration: InputDecoration(
                      labelText: 'Segundo Nombre',
                      filled: true,
                      fillColor: tema.surface,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _apellidoCtrl,
                    decoration: InputDecoration(
                      labelText: 'Primer Apellido *',
                      filled: true,
                      fillColor: tema.surface,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _segundoApellidoCtrl,
                    decoration: InputDecoration(
                      labelText: 'Segundo Apellido',
                      filled: true,
                      fillColor: tema.surface,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _fnacCtrl,
                    readOnly: true,
                    onTap: _seleccionarFechaNacimiento,
                    decoration: InputDecoration(
                      labelText: 'Fecha de Nacimiento *',
                      hintText: 'Toca para seleccionar',
                      helperText: edadCalculadaActual != null && edadCalculadaActual >= 0
                          ? 'Edad calculada: $edadCalculadaActual años'
                          : null,
                      suffixIcon: Icon(Icons.calendar_today, size: 18, color: tema.primary),
                      filled: true,
                      fillColor: tema.surface,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _sexoSel,
                    decoration: InputDecoration(
                      labelText: 'Sexo *',
                      filled: true,
                      fillColor: tema.surface,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    items: const ['Femenino', 'Masculino', 'Otro']
                        .map((s) => DropdownMenuItem<String>(value: s, child: Text(s)))
                        .toList(),
                    onChanged: (v) => setState(() => _sexoSel = (v ?? 'Femenino').toString()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _correoCtrl,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: 'Correo Electrónico *',
                hintText: 'ejemplo@correo.com',
                prefixIcon: Icon(Icons.email_outlined, size: 19, color: tema.primary),
                filled: true,
                fillColor: tema.surface,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Dirección del Paciente',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: tema.textPrimary),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _paisDireccionSel,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'País *',
                      filled: true,
                      fillColor: tema.surface,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    items: _kPaisesDireccion
                        .map((p) => DropdownMenuItem<String>(value: p.toString(), child: Text(p.toString())))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _paisDireccionSel = v);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _estadoCtrl,
                    decoration: InputDecoration(
                      labelText: 'Estado / Provincia *',
                      hintText: 'Ej: Miranda, Distrito Capital...',
                      filled: true,
                      fillColor: tema.surface,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _direccionCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: 'Dirección *',
                hintText: 'Urbanización, avenida, calle, edificio o casa...',
                filled: true,
                fillColor: tema.surface,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                OutlinedButton(
                  onPressed: () => setState(() => _pasoPresupuesto = 1),
                  child: const Text('Atrás'),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tema.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () {
                      if (_validarPaso2YAvanzar()) {
                        setState(() => _pasoPresupuesto = 3);
                      }
                    },
                    child: const Text('Siguiente: Servicios', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ],

          if (_pasoPresupuesto == 3) ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: tema.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(Icons.how_to_reg_outlined, size: 18, color: tema.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Paciente: ${_nombreCtrl.text} ${_apellidoCtrl.text} ($_tipoDocSel-${_soloDigitosDocumento(_cedulaCtrl.text)})',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: tema.primary),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Paso 3: Selecciona los Servicios (Pago de Contado)',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: tema.textPrimary),
            ),
            const SizedBox(height: 6),
            if (serviciosContado.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'No hay servicios de contado disponibles actualmente.',
                  style: TextStyle(fontSize: 13, color: tema.textSecondary),
                ),
              )
            else
              ...serviciosContado.map((srv) {
                final id = int.tryParse((srv['id'] ?? '0').toString()) ?? 0;
                final nombre = (srv['nombre'] ?? 'Servicio').toString();
                final precio = (srv['precio_usd'] ?? srv['precio'] ?? '0').toString();
                final marcado = _serviciosPresupuestoIds.contains(id);

                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: tema.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: marcado ? tema.primary : tema.borderSoft),
                  ),
                  child: CheckboxListTile(
                    value: marcado,
                    activeColor: tema.primary,
                    title: Text(
                      nombre,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: tema.textPrimary),
                    ),
                    subtitle: Text(
                      'Contado • \$$precio USD',
                      style: TextStyle(fontSize: 12, color: tema.primary, fontWeight: FontWeight.bold),
                    ),
                    onChanged: (v) {
                      setState(() {
                        if (v == true) {
                          if (!_serviciosPresupuestoIds.contains(id)) _serviciosPresupuestoIds.add(id);
                        } else {
                          _serviciosPresupuestoIds.remove(id);
                        }
                      });
                    },
                  ),
                );
              }),
            if (_serviciosPresupuestoIds.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: tema.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: tema.primary.withValues(alpha: 0.4)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Total Estimado:',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: tema.textPrimary),
                    ),
                    Text(
                      '\$${totalSeleccionadoUsd.toStringAsFixed(2)} USD',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: tema.primary),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                OutlinedButton(
                  onPressed: () => setState(() => _pasoPresupuesto = _pacienteExistente ? 1 : 2),
                  child: const Text('Atrás'),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tema.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: _serviciosPresupuestoIds.isEmpty
                        ? null
                        : () {
                            setState(() {
                              _pdfPresupuestoUrl = null;
                              _pasoPresupuesto = 4;
                            });
                          },
                    child: const Text('Continuar al Paso 4', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ],

          if (_pasoPresupuesto == 4) ...[
            Text(
              'Paso 4: Confirmar y Generar PDF',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: tema.textPrimary),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: tema.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: tema.borderSoft),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'A nombre de: ${_nombreCtrl.text} ${_segundoNombreCtrl.text} ${_apellidoCtrl.text} ${_segundoApellidoCtrl.text}'
                        .replaceAll(RegExp(r'\s+'), ' ')
                        .trim(),
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: tema.textPrimary),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Documento: $_tipoDocSel-${_soloDigitosDocumento(_cedulaCtrl.text)} • WhatsApp: $waFormateado',
                    style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
                  ),
                  if (_correoCtrl.text.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Correo: ${_correoCtrl.text.trim()}',
                      style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
                    ),
                  ],
                  if (_direccionCtrl.text.trim().isNotEmpty || _estadoCtrl.text.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Dirección: ${_direccionCtrl.text.trim()}${_estadoCtrl.text.trim().isNotEmpty ? ", ${_estadoCtrl.text.trim()}" : ""}, $_paisDireccionSel',
                      style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
                    ),
                  ],
                  const Divider(height: 16),
                  ...serviciosContado
                      .where((s) => _serviciosPresupuestoIds.contains(int.tryParse((s['id'] ?? '0').toString()) ?? 0))
                      .map((s) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text('• ${s['nombre']}', style: TextStyle(fontSize: 13, color: tema.textPrimary)),
                          ),
                          Text(
                            '\$${s['precio_usd'] ?? s['precio']}',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: tema.textPrimary),
                          ),
                        ],
                      ),
                    );
                  }),
                  const Divider(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('TOTAL PRESUPUESTO:', style: TextStyle(fontWeight: FontWeight.bold)),
                      Text(
                        '\$${totalSeleccionadoUsd.toStringAsFixed(2)} USD',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: tema.primary),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (_pdfPresupuestoUrl == null)
              Row(
                children: [
                  OutlinedButton(
                    onPressed: _enviandoPresupuesto ? null : () => setState(() => _pasoPresupuesto = 3),
                    child: const Text('Atrás'),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: tema.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: _enviandoPresupuesto ? null : _guardarYGenerarPresupuestoPdf,
                      icon: _enviandoPresupuesto
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.picture_as_pdf_rounded, size: 20),
                      label: Text(
                        _enviandoPresupuesto ? 'Generando PDF...' : 'Guardar y Descargar PDF',
                        style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              )
            else ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.green.shade300),
                ),
                child: Text(
                  '¡Presupuesto #${_presupuestoGeneradoId ?? ''} guardado exitosamente a nombre de ${_nombreCtrl.text} ${_apellidoCtrl.text}!',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.green.shade800),
                ),
              ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () => launchUrl(Uri.parse(_pdfPresupuestoUrl!), mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('Abrir / Descargar PDF del Presupuesto', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () {
                  setState(() {
                    _serviciosPresupuestoIds.clear();
                    _pdfPresupuestoUrl = null;
                    _pasoPresupuesto = 1;
                  });
                },
                child: Text('Generar otro presupuesto', style: TextStyle(color: tema.primary)),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _chipPasoPresupuesto(AppThemeController tema, int numPaso, String etiqueta) {
    final activo = _pasoPresupuesto == numPaso;
    final completado = _pasoPresupuesto > numPaso;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        decoration: BoxDecoration(
          color: activo
              ? tema.primary
              : (completado ? tema.primary.withValues(alpha: 0.16) : tema.surface),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: activo || completado ? tema.primary : tema.borderSoft),
        ),
        child: Text(
          '$numPaso. $etiqueta',
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: activo ? Colors.white : (completado ? tema.primary : tema.textSecondary),
          ),
        ),
      ),
    );
  }
}
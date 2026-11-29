import 'package:flutter/material.dart';
import '../../core/api_service.dart';
import '../../core/theme_service.dart';

class NotificacionesMasterTab extends StatefulWidget {
  final Map usuario;

  const NotificacionesMasterTab({super.key, required this.usuario});

  @override
  State<NotificacionesMasterTab> createState() => _NotificacionesMasterTabState();
}

class _NotificacionesMasterTabState extends State<NotificacionesMasterTab> {
  bool _cargando = true;
  bool _guardando = false;
  bool _probandoEmail = false;
  bool _probandoWhatsapp = false;
  bool _mostrarPasswordSmtp = false;
  bool _mostrarVistaPreviaHtml = false;

  // Controladores SMTP
  bool _smtpActivo = true;
  final _smtpHostCtrl = TextEditingController();
  final _smtpPortCtrl = TextEditingController(text: '465');
  String _smtpEncryption = 'ssl';
  final _smtpUserCtrl = TextEditingController();
  final _smtpPassCtrl = TextEditingController();
  final _smtpFromEmailCtrl = TextEditingController();
  final _smtpFromNameCtrl = TextEditingController(text: 'GinevApp Sistema Médico');
  final _emailPruebaCtrl = TextEditingController();

  // Controladores WhatsApp Evolution API
  bool _waActivo = true;
  final _waUrlCtrl = TextEditingController();
  final _waInstanceCtrl = TextEditingController();
  final _waApiKeyCtrl = TextEditingController();
  final _waPlantillaOtpCtrl = TextEditingController();
  final _waPruebaCtrl = TextEditingController();

  // Plantillas HTML editables
  String _plantillaSeleccionada = 'email_plantilla_otp';
  final Map<String, Map<String, dynamic>> _plantillas = {
    'email_plantilla_otp': {
      'titulo': 'Código de Verificación (OTP)',
      'variables': ['{nombre}', '{codigo}'],
      'asuntoCtrl': TextEditingController(),
      'htmlCtrl': TextEditingController(),
    },
    'email_plantilla_bienvenida_medico': {
      'titulo': 'Bienvenida / Aprobación de Médico',
      'variables': ['{nombre}', '{especialidad}', '{whatsapp}'],
      'asuntoCtrl': TextEditingController(),
      'htmlCtrl': TextEditingController(),
    },
    'email_plantilla_cita_confirmada': {
      'titulo': 'Confirmación de Cita Médica',
      'variables': ['{nombre}', '{medico}', '{especialidad}', '{fecha}', '{hora}', '{sede}'],
      'asuntoCtrl': TextEditingController(),
      'htmlCtrl': TextEditingController(),
    },
    'email_plantilla_documento_medico': {
      'titulo': 'Envío de Informe / Récipe Médico',
      'variables': ['{nombre}', '{medico}', '{fecha}', '{enlace_pdf}'],
      'asuntoCtrl': TextEditingController(),
      'htmlCtrl': TextEditingController(),
    },
  };

  int get _masterId {
    final uid = int.tryParse((widget.usuario['user_id'] ?? '0').toString()) ?? 0;
    if (uid > 0) return uid;
    return int.tryParse((widget.usuario['id'] ?? '0').toString()) ?? 0;
  }

  @override
  void initState() {
    super.initState();
    _emailPruebaCtrl.text = (widget.usuario['email'] ?? '').toString().trim();
    _waPruebaCtrl.text = (widget.usuario['whatsapp'] ?? '').toString().trim();
    _cargarConfiguracion();
  }

  @override
  void dispose() {
    _smtpHostCtrl.dispose();
    _smtpPortCtrl.dispose();
    _smtpUserCtrl.dispose();
    _smtpPassCtrl.dispose();
    _smtpFromEmailCtrl.dispose();
    _smtpFromNameCtrl.dispose();
    _emailPruebaCtrl.dispose();
    _waUrlCtrl.dispose();
    _waInstanceCtrl.dispose();
    _waApiKeyCtrl.dispose();
    _waPlantillaOtpCtrl.dispose();
    _waPruebaCtrl.dispose();
    for (final p in _plantillas.values) {
      (p['asuntoCtrl'] as TextEditingController).dispose();
      (p['htmlCtrl'] as TextEditingController).dispose();
    }
    super.dispose();
  }

  Future<void> _cargarConfiguracion() async {
    setState(() => _cargando = true);
    final res = await ApiService.obtenerConfiguracionMaster(_masterId);
    if (!mounted) return;

    if (res is Map && res['status'] == 'success') {
      final cfg = (res['configuracion'] is Map) ? res['configuracion'] as Map : {};
      final meta = (res['plantillas_meta'] is Map) ? res['plantillas_meta'] as Map : {};

      _smtpActivo = (cfg['smtp_activo'] ?? '1').toString() != '0';
      _smtpHostCtrl.text = (cfg['smtp_host'] ?? '').toString();
      _smtpPortCtrl.text = (cfg['smtp_port'] ?? '465').toString();
      final enc = (cfg['smtp_encryption'] ?? 'ssl').toString().toLowerCase();
      _smtpEncryption = ['ssl', 'tls', 'none'].contains(enc) ? enc : 'ssl';
      _smtpUserCtrl.text = (cfg['smtp_user'] ?? '').toString();
      _smtpPassCtrl.text = (cfg['smtp_pass'] ?? '').toString();
      _smtpFromEmailCtrl.text = (cfg['smtp_from_email'] ?? '').toString();
      _smtpFromNameCtrl.text = (cfg['smtp_from_name'] ?? 'GinevApp Sistema Médico').toString();

      _waActivo = (cfg['whatsapp_otp_activo'] ?? '1').toString() != '0';
      _waUrlCtrl.text = (cfg['evolution_url'] ?? '').toString();
      _waInstanceCtrl.text = (cfg['evolution_instance'] ?? '').toString();
      _waApiKeyCtrl.text = (cfg['evolution_apikey'] ?? '').toString();
      _waPlantillaOtpCtrl.text =
          (cfg['whatsapp_plantilla_otp'] ?? 'Su código de acceso es: {codigo}').toString();

      _plantillas.forEach((clave, item) {
        final metaItem = meta[clave] is Map ? meta[clave] as Map : {};
        final asuntoCtrl = item['asuntoCtrl'] as TextEditingController;
        final htmlCtrl = item['htmlCtrl'] as TextEditingController;
        asuntoCtrl.text =
            (cfg['${clave}_asunto'] ?? metaItem['asunto'] ?? 'Notificación GinevApp').toString();
        htmlCtrl.text = (cfg[clave] ?? metaItem['html'] ?? '').toString();
      });
    } else {
      _mostrarSnack(
        (res is Map ? res['mensaje'] : 'Error al cargar configuración').toString(),
        esError: true,
      );
    }

    setState(() => _cargando = false);
  }

  Future<void> _guardarTodo() async {
    setState(() => _guardando = true);

    final payload = <String, dynamic>{
      'smtp_activo': _smtpActivo ? '1' : '0',
      'smtp_host': _smtpHostCtrl.text.trim(),
      'smtp_port': _smtpPortCtrl.text.trim(),
      'smtp_encryption': _smtpEncryption,
      'smtp_user': _smtpUserCtrl.text.trim(),
      'smtp_pass': _smtpPassCtrl.text,
      'smtp_from_email': _smtpFromEmailCtrl.text.trim(),
      'smtp_from_name': _smtpFromNameCtrl.text.trim(),
      'whatsapp_otp_activo': _waActivo ? '1' : '0',
      'evolution_url': _waUrlCtrl.text.trim(),
      'evolution_instance': _waInstanceCtrl.text.trim(),
      'evolution_apikey': _waApiKeyCtrl.text.trim(),
      'whatsapp_plantilla_otp': _waPlantillaOtpCtrl.text,
    };

    _plantillas.forEach((clave, item) {
      payload[clave] = (item['htmlCtrl'] as TextEditingController).text;
      payload['${clave}_asunto'] = (item['asuntoCtrl'] as TextEditingController).text.trim();
    });

    final res = await ApiService.guardarNotificacionesMaster(_masterId, payload);
    if (!mounted) return;
    setState(() => _guardando = false);

    if (res is Map && res['status'] == 'success') {
      _mostrarSnack((res['mensaje'] ?? 'Configuración guardada correctamente.').toString());
    } else {
      _mostrarSnack(
        (res is Map ? res['mensaje'] : 'No se pudo guardar la configuración.').toString(),
        esError: true,
      );
    }
  }

  Future<void> _enviarPruebaEmail() async {
    final destino = _emailPruebaCtrl.text.trim();
    if (destino.isEmpty || !destino.contains('@')) {
      _mostrarSnack('Ingresa un correo electrónico válido para la prueba.', esError: true);
      return;
    }

    setState(() => _probandoEmail = true);
    final actual = _plantillas[_plantillaSeleccionada]!;
    final res = await ApiService.probarEmailMaster(_masterId, {
      'email_destino': destino,
      'smtp_host': _smtpHostCtrl.text.trim(),
      'smtp_port': _smtpPortCtrl.text.trim(),
      'smtp_encryption': _smtpEncryption,
      'smtp_user': _smtpUserCtrl.text.trim(),
      'smtp_pass': _smtpPassCtrl.text,
      'smtp_from_email': _smtpFromEmailCtrl.text.trim(),
      'smtp_from_name': _smtpFromNameCtrl.text.trim(),
      'asunto_prueba': (actual['asuntoCtrl'] as TextEditingController).text.trim(),
      'html_prueba': (actual['htmlCtrl'] as TextEditingController).text,
    });
    if (!mounted) return;
    setState(() => _probandoEmail = false);

    if (res is Map && res['status'] == 'success') {
      _mostrarSnack((res['mensaje'] ?? 'Correo de prueba enviado.').toString());
    } else {
      _mostrarSnack(
        (res is Map ? res['mensaje'] : 'Error al enviar correo de prueba.').toString(),
        esError: true,
      );
    }
  }

  Future<void> _enviarPruebaWhatsapp() async {
    final tel = _waPruebaCtrl.text.trim();
    if (tel.isEmpty) {
      _mostrarSnack('Ingresa un número de WhatsApp destino para la prueba.', esError: true);
      return;
    }

    setState(() => _probandoWhatsapp = true);
    final res = await ApiService.probarWhatsappMaster(_masterId, {
      'whatsapp': tel,
      'evolution_url': _waUrlCtrl.text.trim(),
      'evolution_instance': _waInstanceCtrl.text.trim(),
      'evolution_apikey': _waApiKeyCtrl.text.trim(),
      'whatsapp_plantilla_otp': _waPlantillaOtpCtrl.text,
    });
    if (!mounted) return;
    setState(() => _probandoWhatsapp = false);

    if (res is Map && res['status'] == 'success') {
      _mostrarSnack((res['mensaje'] ?? 'WhatsApp de prueba enviado.').toString());
    } else {
      _mostrarSnack(
        (res is Map ? res['mensaje'] : 'Error al enviar WhatsApp de prueba.').toString(),
        esError: true,
      );
    }
  }

  void _insertarVariableEnHtml(String variable) {
    final ctrl = _plantillas[_plantillaSeleccionada]!['htmlCtrl'] as TextEditingController;
    final texto = ctrl.text;
    final sel = ctrl.selection;
    if (sel.isValid && sel.start >= 0) {
      final nuevoTexto = texto.replaceRange(sel.start, sel.end, variable);
      ctrl.value = TextEditingValue(
        text: nuevoTexto,
        selection: TextSelection.collapsed(offset: sel.start + variable.length),
      );
    } else {
      ctrl.text = '$texto $variable';
    }
    setState(() {});
  }

  String _generarTextoPlanoVistaPrevia(String htmlRaw) {
    final reemplazos = {
      '{nombre}': 'María Rodríguez',
      '{codigo}': '948210',
      '{medico}': 'Dr. Carlos Méndez',
      '{especialidad}': 'Ginecología y Obstetricia',
      '{fecha}': '29/11/2026',
      '{hora}': '10:30 AM',
      '{sede}': 'Consultorio Principal - Torre Médica',
      '{whatsapp}': '584121234567',
      '{enlace_pdf}': 'https://api.ginevapp.com/documento.pdf',
    };
    var procesado = htmlRaw;
    reemplazos.forEach((k, v) {
      procesado = procesado.replaceAll(k, v);
    });
    return procesado
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</(p|div|h1|h2|h3|tr)>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  void _mostrarSnack(String mensaje, {bool esError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensaje),
        backgroundColor: esError ? Colors.red.shade700 : Colors.green.shade700,
      ),
    );
  }

  InputDecoration _decoracionInput(AppThemeController tema, String label, {String? hint, Widget? suffix}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      suffixIcon: suffix,
      filled: true,
      fillColor: tema.background,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: tema.borderSoft),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: tema.borderSoft),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: tema.primary, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final esEscritorio = MediaQuery.of(context).size.width >= 900;

    if (_cargando) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(48),
          child: CircularProgressIndicator(color: tema.primary),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Cabecera del módulo
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: tema.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: tema.borderSoft),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    backgroundColor: tema.primary.withValues(alpha: 0.12),
                    child: Icon(Icons.mark_email_read_outlined, color: tema.primary),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Configuración de Correo, Plantillas HTML y Notificaciones',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: tema.textPrimary),
                      ),
                      Text(
                        'Conecta la cuenta SMTP saliente, edita el diseño HTML de cada correo y prueba envíos en vivo.',
                        style: TextStyle(fontSize: 12, color: tema.textSecondary),
                      ),
                    ],
                  ),
                ],
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _guardando ? null : _guardarTodo,
                icon: _guardando
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.save_outlined, size: 18),
                label: Text(
                  _guardando ? 'Guardando...' : 'Guardar Configuración',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Fila superior: Conexión SMTP + WhatsApp Evolution API
        if (esEscritorio)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: _construirCardSmtp(tema)),
              const SizedBox(width: 18),
              Expanded(flex: 2, child: _construirCardWhatsapp(tema)),
            ],
          )
        else ...[
          _construirCardSmtp(tema),
          const SizedBox(height: 18),
          _construirCardWhatsapp(tema),
        ],

        const SizedBox(height: 20),

        // Editor de Plantillas HTML Profesionales
        _construirCardEditorHtml(tema, esEscritorio),
      ],
    );
  }

  Widget _construirCardSmtp(AppThemeController tema) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.alternate_email_rounded, color: tema.primary, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'Conexión de Cuenta de Correo (SMTP)',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: tema.textPrimary),
                  ),
                ],
              ),
              Switch(
                value: _smtpActivo,
                activeTrackColor: tema.primary,
                onChanged: (v) => setState(() => _smtpActivo = v),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _smtpHostCtrl,
                  decoration: _decoracionInput(tema, 'Servidor SMTP (Host)', hint: 'smtp.gmail.com / mail.tudominio.com'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 1,
                child: TextField(
                  controller: _smtpPortCtrl,
                  keyboardType: TextInputType.number,
                  decoration: _decoracionInput(tema, 'Puerto', hint: '465'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 1,
                child: DropdownButtonFormField<String>(
                  initialValue: _smtpEncryption,
                  decoration: _decoracionInput(tema, 'Cifrado'),
                  items: const [
                    DropdownMenuItem(value: 'ssl', child: Text('SSL')),
                    DropdownMenuItem(value: 'tls', child: Text('TLS')),
                    DropdownMenuItem(value: 'none', child: Text('Ninguno')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _smtpEncryption = v);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _smtpUserCtrl,
                  decoration: _decoracionInput(tema, 'Usuario / Cuenta SMTP', hint: 'notificaciones@ginevapp.com'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _smtpPassCtrl,
                  obscureText: !_mostrarPasswordSmtp,
                  decoration: _decoracionInput(
                    tema,
                    'Contraseña o Clave de Aplicación',
                    suffix: IconButton(
                      icon: Icon(
                        _mostrarPasswordSmtp ? Icons.visibility_off : Icons.visibility,
                        size: 18,
                        color: tema.textSecondary,
                      ),
                      onPressed: () => setState(() => _mostrarPasswordSmtp = !_mostrarPasswordSmtp),
                    ),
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
                  controller: _smtpFromEmailCtrl,
                  decoration: _decoracionInput(tema, 'Correo Remitente (From)', hint: 'no-reply@ginevapp.com'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _smtpFromNameCtrl,
                  decoration: _decoracionInput(tema, 'Nombre Remitente', hint: 'GinevApp Sistema Médico'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: tema.background,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tema.borderSoft),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _emailPruebaCtrl,
                    decoration: _decoracionInput(
                      tema,
                      'Correo destino para prueba en vivo',
                      hint: 'tucorreo@dominio.com',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tema.primaryDark,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: _probandoEmail ? null : _enviarPruebaEmail,
                  icon: _probandoEmail
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.send_outlined, size: 16),
                  label: const Text('Probar Correo', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirCardWhatsapp(AppThemeController tema) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.chat_outlined, color: tema.primary, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'WhatsApp OTP (Evolution API)',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: tema.textPrimary),
                  ),
                ],
              ),
              Switch(
                value: _waActivo,
                activeTrackColor: tema.primary,
                onChanged: (v) => setState(() => _waActivo = v),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _waUrlCtrl,
            decoration: _decoracionInput(tema, 'Server URL Evolution API', hint: 'https://...'),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _waInstanceCtrl,
                  decoration: _decoracionInput(tema, 'Instancia'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _waApiKeyCtrl,
                  decoration: _decoracionInput(tema, 'API Key'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _waPlantillaOtpCtrl,
            maxLines: 2,
            decoration: _decoracionInput(tema, 'Plantilla WhatsApp OTP ({codigo})'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _waPruebaCtrl,
                  decoration: _decoracionInput(tema, 'WhatsApp Prueba', hint: '584121234567'),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.teal.shade700,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _probandoWhatsapp ? null : _enviarPruebaWhatsapp,
                child: _probandoWhatsapp
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Probar WA', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _construirCardEditorHtml(AppThemeController tema, bool esEscritorio) {
    final actual = _plantillas[_plantillaSeleccionada]!;
    final asuntoCtrl = actual['asuntoCtrl'] as TextEditingController;
    final htmlCtrl = actual['htmlCtrl'] as TextEditingController;
    final variables = (actual['variables'] as List).cast<String>();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.code_rounded, color: tema.primary, size: 22),
                  const SizedBox(width: 8),
                  Text(
                    'Editor de Plantillas HTML de Correo Electrónico',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: tema.textPrimary),
                  ),
                ],
              ),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, icon: Icon(Icons.edit_note, size: 16), label: Text('Código HTML')),
                  ButtonSegment(value: true, icon: Icon(Icons.visibility_outlined, size: 16), label: Text('Vista Previa')),
                ],
                selected: {_mostrarVistaPreviaHtml},
                onSelectionChanged: (s) => setState(() => _mostrarVistaPreviaHtml = s.first),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Selector de Evento / Plantilla
          DropdownButtonFormField<String>(
            initialValue: _plantillaSeleccionada,
            decoration: _decoracionInput(tema, 'Selecciona la notificación a personalizar'),
            items: _plantillas.entries.map((entry) {
              return DropdownMenuItem<String>(
                value: entry.key,
                child: Text(
                  entry.value['titulo'].toString(),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              );
            }).toList(),
            onChanged: (val) {
              if (val != null) setState(() => _plantillaSeleccionada = val);
            },
          ),
          const SizedBox(height: 12),

          // Asunto del Correo
          TextField(
            controller: asuntoCtrl,
            decoration: _decoracionInput(tema, 'Asunto del Correo Electrónico'),
          ),
          const SizedBox(height: 12),

          // Chips de Variables Dinámicas Insertables
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Variables disponibles (clic para insertar):',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: tema.textSecondary),
              ),
              ...variables.map(
                (v) => ActionChip(
                  backgroundColor: tema.primary.withValues(alpha: 0.1),
                  side: BorderSide(color: tema.primary.withValues(alpha: 0.3)),
                  label: Text(
                    v,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: tema.primary),
                  ),
                  onPressed: () => _insertarVariableEnHtml(v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (!_mostrarVistaPreviaHtml)
            TextField(
              controller: htmlCtrl,
              maxLines: 14,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
              decoration: _decoracionInput(
                tema,
                'Código Fuente HTML del Mensaje',
                hint: '<div>...</div>',
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: tema.background,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: tema.borderSoft),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: tema.primaryDark,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
                    ),
                    child: Text(
                      'Asunto: ${asuntoCtrl.text.replaceAll('{codigo}', '948210').replaceAll('{nombre}', 'María Rodríguez').replaceAll('{fecha}', '29/11/2026').replaceAll('{hora}', '10:30 AM')}',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(10)),
                      border: Border.all(color: tema.borderSoft),
                    ),
                    child: SelectableText(
                      _generarTextoPlanoVistaPrevia(htmlCtrl.text),
                      style: TextStyle(fontSize: 14, height: 1.5, color: tema.textPrimary),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Nota: Para ver el renderizado HTML completo con estilos CSS, usa el botón "Probar Correo" en el bloque superior para enviarlo a tu bandeja.',
                    style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: tema.textSecondary),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
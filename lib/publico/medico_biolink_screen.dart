import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/api_service.dart';
import '../core/theme_service.dart';
import 'biolink_agendar_cita_widget.dart';
import 'biolink_info_secciones.dart';
import 'biolink_presupuesto_widget.dart';

class MedicoBiolinkScreen extends StatefulWidget {
  final String slugOId;

  const MedicoBiolinkScreen({super.key, required this.slugOId});

  @override
  State<MedicoBiolinkScreen> createState() => _MedicoBiolinkScreenState();
}

class _MedicoBiolinkScreenState extends State<MedicoBiolinkScreen> {
  bool _cargando = true;
  String? _errorCarga;

  Map _medico = {};
  List _sedes = [];
  List _calendarios = [];
  List _horariosGeneral = [];
  List _servicios = [];
  int? _sedeInicialId;

  // Control de sección abierta: '' | 'agendar' | 'servicios' | 'horarios' | 'presupuesto'
  String _seccionAbierta = '';

  @override
  void initState() {
    super.initState();
    _cargarDatosBiolink();
  }

  Future<void> _cargarDatosBiolink() async {
    setState(() {
      _cargando = true;
      _errorCarga = null;
    });

    final res = await ApiService.obtenerBiolinkMedico(widget.slugOId);
    if (!mounted) return;

    if (res is Map && (res['status'] == 'success' || res['ok'] == true)) {
      final data = res['data'] is Map ? res['data'] as Map : res;
      final medicoData = data['medico'] is Map ? data['medico'] as Map : data;
      final sedesRaw = data['sedes'] ?? medicoData['sedes'] ?? [];
      final calendariosRaw = data['calendarios'] ?? medicoData['calendarios'] ?? [];
      final horariosRaw = data['horarios_general'] ?? [];
      final serviciosRaw = data['servicios'] ?? medicoData['servicios'] ?? [];

      final sedesLista = sedesRaw is List ? List.from(sedesRaw) : [];
      int? primeraSedeId;
      if (sedesLista.isNotEmpty && sedesLista.first is Map) {
        primeraSedeId = int.tryParse((sedesLista.first['id'] ?? '').toString());
      }

      setState(() {
        _medico = medicoData;
        _sedes = sedesLista;
        _calendarios = calendariosRaw is List ? List.from(calendariosRaw) : [];
        _horariosGeneral = horariosRaw is List ? List.from(horariosRaw) : [];
        _servicios = serviciosRaw is List ? List.from(serviciosRaw) : [];
        _sedeInicialId = primeraSedeId;
        _cargando = false;
      });
    } else {
      setState(() {
        _errorCarga = (res is Map ? res['mensaje'] : null)?.toString() ??
            'No se pudo cargar el perfil público del especialista.';
        _cargando = false;
      });
    }
  }

  int get _medicoId {
    return int.tryParse((_medico['id'] ?? _medico['medico_id'] ?? widget.slugOId).toString()) ?? 0;
  }

  void _mostrarSnack(String mensaje, {bool esError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensaje),
        backgroundColor: esError ? Colors.red.shade700 : AppThemeController.instance.primary,
      ),
    );
  }

  void _alternarSeccion(String clave) {
    setState(() {
      _seccionAbierta = (_seccionAbierta == clave) ? '' : clave;
    });
  }

  Future<void> _abrirCheckInQr() async {
    final urlBaseApi = ApiService.baseUrl.replaceAll(RegExp(r'/api/?$'), '');
    final urlCheckIn = '$urlBaseApi/marcar-llegada?medico_id=$_medicoId';
    final uri = Uri.tryParse(urlCheckIn);

    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      _mostrarSnack('No se pudo abrir el enlace de llegada.', esError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;

    if (_cargando) {
      return Scaffold(
        backgroundColor: tema.background,
        body: Center(child: CircularProgressIndicator(color: tema.primary)),
      );
    }

    if (_errorCarga != null) {
      return Scaffold(
        backgroundColor: tema.background,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline, size: 48, color: tema.primary),
                const SizedBox(height: 12),
                Text(
                  _errorCarga!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: tema.textPrimary),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tema.primary,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _cargarDatosBiolink,
                  child: const Text('Reintentar'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final nombre = (_medico['nombre'] ?? '').toString();
    final apellido = (_medico['apellido'] ?? '').toString();
    final sexo = (_medico['sexo'] ?? '').toString().toLowerCase();
    final prefijo = (sexo == 'femenino' || sexo == 'f') ? 'Dra.' : 'Dr.';
    final especialidad = (_medico['especialidad'] ?? 'Especialista Médico').toString();
    final tagline = (_medico['tagline'] ?? '').toString();
    final bio = (_medico['bio'] ?? '').toString();
    final avatarUrl = (_medico['avatar_url'] ?? _medico['foto_url'] ?? '').toString();
    final instagram = (_medico['instagram'] ?? '').toString();
    final tiktok = (_medico['tiktok'] ?? '').toString();
    final web = (_medico['sitio_web'] ?? _medico['web'] ?? '').toString();

    return Scaffold(
      backgroundColor: tema.background,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: tema.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: tema.borderSoft),
                    boxShadow: [
                      BoxShadow(
                        color: tema.primaryDark.withValues(alpha: 0.06),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: CircleAvatar(
                          radius: 48,
                          backgroundColor: tema.primary.withValues(alpha: 0.14),
                          backgroundImage: avatarUrl.isNotEmpty ? NetworkImage(avatarUrl) : null,
                          child: avatarUrl.isEmpty
                              ? Icon(Icons.person_rounded, size: 48, color: tema.primary)
                              : null,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        '$prefijo $nombre $apellido'.trim(),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: tema.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                          decoration: BoxDecoration(
                            color: tema.primary.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            especialidad,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: tema.primary,
                            ),
                          ),
                        ),
                      ),
                      if (tagline.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          tagline,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: tema.textSecondary,
                          ),
                        ),
                      ],
                      if (bio.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          bio,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.45,
                            color: tema.textSecondary,
                          ),
                        ),
                      ],
                      if (instagram.isNotEmpty || tiktok.isNotEmpty || web.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            if (instagram.isNotEmpty)
                              _chipRedSocial(tema, Icons.camera_alt_outlined, instagram),
                            if (tiktok.isNotEmpty)
                              _chipRedSocial(tema, Icons.music_note_outlined, tiktok),
                            if (web.isNotEmpty)
                              _chipRedSocial(tema, Icons.language_outlined, web),
                          ],
                        ),
                      ],

                      const SizedBox(height: 22),

                      // 1. AGENDAR CITA
                      _botonPrincipalBiolink(
                        tema: tema,
                        icono: Icons.calendar_month_rounded,
                        titulo: 'Agendar Cita',
                        subtitulo: 'Reserva tu consulta médica online',
                        activo: _seccionAbierta == 'agendar',
                        destacado: true,
                        onTap: () => _alternarSeccion('agendar'),
                      ),
                      if (_seccionAbierta == 'agendar') ...[
                        const SizedBox(height: 10),
                        BiolinkAgendarCitaWidget(
                          medicoId: _medicoId,
                          sedes: _sedes,
                          servicios: _servicios,
                          calendarios: _calendarios,
                          sedeInicialId: _sedeInicialId,
                          onMostrarSnack: _mostrarSnack,
                          onCitaAgendada: () => setState(() => _seccionAbierta = ''),
                        ),
                      ],

                      const SizedBox(height: 12),

                      // 2. SERVICIOS
                      _botonPrincipalBiolink(
                        tema: tema,
                        icono: Icons.medical_services_outlined,
                        titulo: 'Servicios',
                        subtitulo: 'Consultas, estudios y procedimientos',
                        activo: _seccionAbierta == 'servicios',
                        onTap: () => _alternarSeccion('servicios'),
                      ),
                      if (_seccionAbierta == 'servicios') ...[
                        const SizedBox(height: 10),
                        BiolinkServiciosSeccion(servicios: _servicios),
                      ],

                      const SizedBox(height: 12),

                      // 3. HORARIOS Y UBICACIÓN
                      _botonPrincipalBiolink(
                        tema: tema,
                        icono: Icons.location_on_outlined,
                        titulo: 'Horarios y Ubicación',
                        subtitulo: 'Consultorios, mapas y días de atención',
                        activo: _seccionAbierta == 'horarios',
                        onTap: () => _alternarSeccion('horarios'),
                      ),
                      if (_seccionAbierta == 'horarios') ...[
                        const SizedBox(height: 10),
                        BiolinkHorariosUbicacionSeccion(
                          sedes: _sedes,
                          horariosGeneral: _horariosGeneral,
                        ),
                      ],

                      const SizedBox(height: 12),

                      // 4. PRESUPUESTOS
                      _botonPrincipalBiolink(
                        tema: tema,
                        icono: Icons.request_quote_outlined,
                        titulo: 'Presupuestos',
                        subtitulo: 'Cotiza y descarga tu presupuesto en PDF',
                        activo: _seccionAbierta == 'presupuesto',
                        onTap: () => _alternarSeccion('presupuesto'),
                      ),
                      if (_seccionAbierta == 'presupuesto') ...[
                        const SizedBox(height: 10),
                        BiolinkPresupuestoWidget(
                          medicoId: _medicoId,
                          servicios: _servicios,
                          onMostrarSnack: _mostrarSnack,
                        ),
                      ],

                      const SizedBox(height: 12),

                      // 5. ANUNCIAR LLEGADA (QR)
                      _botonPrincipalBiolink(
                        tema: tema,
                        icono: Icons.qr_code_scanner_rounded,
                        titulo: 'Anunciar Llegada (QR)',
                        subtitulo: 'Abre el acceso para escanear el QR del consultorio',
                        activo: false,
                        onTap: _abrirCheckInQr,
                        iconoDerecha: Icons.qr_code_2_rounded,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 22),
                Text(
                  'Agenda digital impulsada por GinevApp',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: tema.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _botonPrincipalBiolink({
    required AppThemeController tema,
    required IconData icono,
    required String titulo,
    required String subtitulo,
    required bool activo,
    required VoidCallback onTap,
    bool destacado = false,
    IconData? iconoDerecha,
  }) {
    final colorFondo = destacado
        ? (activo ? tema.primaryDark : tema.primary)
        : (activo ? tema.primary.withValues(alpha: 0.12) : tema.background);
    final colorTexto = destacado ? Colors.white : tema.textPrimary;
    final colorSub = destacado ? Colors.white.withValues(alpha: 0.88) : tema.textSecondary;
    final colorIcono = destacado ? Colors.white : tema.primary;

    return Material(
      color: colorFondo,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: destacado ? tema.primary : (activo ? tema.primary : tema.borderSoft),
              width: activo ? 1.6 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: destacado
                      ? Colors.white.withValues(alpha: 0.18)
                      : tema.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icono, color: colorIcono, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: colorTexto,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitulo,
                      style: TextStyle(fontSize: 12, color: colorSub),
                    ),
                  ],
                ),
              ),
              Icon(
                iconoDerecha ??
                    (activo ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded),
                color: colorIcono,
                size: iconoDerecha != null ? 24 : 26,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chipRedSocial(AppThemeController tema, IconData icono, String texto) {
    return InkWell(
      onTap: () {
        Clipboard.setData(ClipboardData(text: texto));
        _mostrarSnack('Copiado: $texto');
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: tema.background,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: tema.borderSoft),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icono, size: 15, color: tema.primary),
            const SizedBox(width: 6),
            Text(
              texto,
              style: TextStyle(
                fontSize: 12,
                color: tema.textPrimary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
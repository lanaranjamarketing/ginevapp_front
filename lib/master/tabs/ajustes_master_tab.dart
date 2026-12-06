import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/api_service.dart';
import '../../core/theme_service.dart';

class AjustesMasterTab extends StatefulWidget {
  final Map usuario;

  const AjustesMasterTab({super.key, required this.usuario});

  @override
  State<AjustesMasterTab> createState() => _AjustesMasterTabState();
}

class _AjustesMasterTabState extends State<AjustesMasterTab> {
  bool _cargando = true;
  bool _guardandoOperativos = false;
  bool _guardandoIa = false;
  bool _precargandoVe = false;
  bool _subiendoIcono = false;
  Uint8List? _iconoBytesLocal;
  String _iconoUrlActual = '';
  final ImagePicker _picker = ImagePicker();

  // Ubicaciones permitidas
  List _ubicaciones = [];
  int _totalMedicosRed = 0;
  String _filtroPais = 'Todos';
  String _filtroEstado = 'Todos';
  final _busquedaCtrl = TextEditingController();

  // Control de países desplegados en el acordeón
  final Set _paisesExpandidos = {};

  // Parámetros Operativos e Identidad
  final _nombrePlataformaCtrl = TextEditingController(text: 'GinevApp');
  final _taglineCtrl = TextEditingController();
  final _soporteWhatsappCtrl = TextEditingController();
  final _soporteEmailCtrl = TextEditingController();
  final _otpMinutosCtrl = TextEditingController(text: '10');
  final _urlTerminosCtrl = TextEditingController();
  final _urlPrivacidadCtrl = TextEditingController();
  final _mensajeMantenimientoCtrl = TextEditingController();

  bool _registroMedicosActivo = true;
  bool _registroPacientesActivo = true;
  bool _aprobacionManualMedicos = true;
  bool _modoMantenimiento = false;

  // Parámetros de Inteligencia Artificial (Gemini & Groq)
  bool _iaActiva = true;
  String _proveedorTranscripcion = 'groq';
  final _geminiApiKeyCtrl = TextEditingController();
  final _geminiModeloCtrl = TextEditingController(text: 'gemini-2.5-flash');
  final _groqApiKeyCtrl = TextEditingController();
  final _groqModeloCtrl = TextEditingController(text: 'whisper-large-v3-turbo');
  bool _mostrarGeminiKey = false;
  bool _mostrarGroqKey = false;

  int get _masterId {
    final uid = int.tryParse((widget.usuario['user_id'] ?? '0').toString()) ?? 0;
    if (uid > 0) return uid;
    return int.tryParse((widget.usuario['id'] ?? '0').toString()) ?? 0;
  }

  @override
  void initState() {
    super.initState();
    _cargarTodo();
  }

  @override
  void dispose() {
    _busquedaCtrl.dispose();
    _nombrePlataformaCtrl.dispose();
    _taglineCtrl.dispose();
    _soporteWhatsappCtrl.dispose();
    _soporteEmailCtrl.dispose();
    _otpMinutosCtrl.dispose();
    _urlTerminosCtrl.dispose();
    _urlPrivacidadCtrl.dispose();
    _mensajeMantenimientoCtrl.dispose();
    _geminiApiKeyCtrl.dispose();
    _geminiModeloCtrl.dispose();
    _groqApiKeyCtrl.dispose();
    _groqModeloCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarTodo() async {
    setState(() => _cargando = true);
    final resultados = await Future.wait([
      ApiService.obtenerUbicacionesMaster(_masterId),
      ApiService.obtenerConfiguracionMaster(_masterId),
    ]);
    if (!mounted) return;

    final resUbi = resultados[0];
    if (resUbi is Map && resUbi['status'] == 'success') {
      final rawList = resUbi['ubicaciones'] is List ? resUbi['ubicaciones'] as List : [];
      _ubicaciones = rawList.map((e) => Map.from(e as Map)).toList();
      _totalMedicosRed = int.tryParse((resUbi['total_medicos'] ?? '0').toString()) ?? 0;
    }

    final resCfg = resultados[1];
    if (resCfg is Map && resCfg['status'] == 'success' && resCfg['configuracion'] is Map) {
      final cfg = resCfg['configuracion'] as Map;
      _nombrePlataformaCtrl.text = (cfg['plataforma_nombre'] ?? 'GinevApp').toString();
      _taglineCtrl.text = (cfg['plataforma_tagline'] ?? '').toString();
      _iconoUrlActual = (cfg['plataforma_icono_url'] ?? '').toString().trim();
      _soporteWhatsappCtrl.text = (cfg['soporte_whatsapp'] ?? '').toString();
      _soporteEmailCtrl.text = (cfg['soporte_email'] ?? '').toString();
      _otpMinutosCtrl.text = (cfg['otp_expiracion_minutos'] ?? '10').toString();
      _urlTerminosCtrl.text = (cfg['url_terminos'] ?? '').toString();
      _urlPrivacidadCtrl.text = (cfg['url_privacidad'] ?? '').toString();
      _mensajeMantenimientoCtrl.text = (cfg['mensaje_mantenimiento'] ?? '').toString();

      _registroMedicosActivo = (cfg['registro_medicos_activo'] ?? '1').toString() != '0';
      _registroPacientesActivo = (cfg['registro_pacientes_activo'] ?? '1').toString() != '0';
      _aprobacionManualMedicos = (cfg['aprobacion_manual_medicos'] ?? '1').toString() != '0';
      _modoMantenimiento = (cfg['modo_mantenimiento'] ?? '0').toString() == '1';

      // Carga de configuración IA
      _iaActiva = (cfg['ia_activa'] ?? '1').toString() != '0';
      final prov = (cfg['ia_proveedor_transcripcion'] ?? 'groq').toString().trim();
      _proveedorTranscripcion = ['groq', 'gemini'].contains(prov) ? prov : 'groq';
      _geminiApiKeyCtrl.text = (cfg['gemini_api_key'] ?? '').toString();
      final gMod = (cfg['gemini_modelo'] ?? '').toString().trim();
      _geminiModeloCtrl.text = gMod.isNotEmpty ? gMod : 'gemini-2.5-flash';
      _groqApiKeyCtrl.text = (cfg['groq_api_key'] ?? '').toString();
      final grMod = (cfg['groq_modelo'] ?? '').toString().trim();
      _groqModeloCtrl.text = grMod.isNotEmpty ? grMod : 'whisper-large-v3-turbo';
    }

    setState(() => _cargando = false);
  }

  Future<void> _seleccionarYSubirIconoPlataforma() async {
    try {
      final XFile? archivo = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 90,
        maxWidth: 1024,
        maxHeight: 1024,
      );
      if (archivo == null) return;

      final bytes = await archivo.readAsBytes();
      if (!mounted) return;

      setState(() {
        _iconoBytesLocal = bytes;
        _subiendoIcono = true;
      });

      final res = await ApiService.subirIconoPlataformaMaster(_masterId, bytes, archivo.name);
      if (!mounted) return;

      setState(() => _subiendoIcono = false);

      if (res is Map && res['status'] == 'success') {
        final nuevaUrl = (res['icono_url'] ?? res['plataforma_icono_url'] ?? '').toString().trim();
        if (nuevaUrl.isNotEmpty) {
          final sep = nuevaUrl.contains('?') ? '&' : '?';
          setState(() {
            _iconoUrlActual = '$nuevaUrl${sep}t=${DateTime.now().millisecondsSinceEpoch}';
          });
        }
        _mostrarSnack((res['mensaje'] ?? 'Ícono de la plataforma actualizado.').toString());
      } else {
        _mostrarSnack(
          (res is Map ? (res['mensaje'] ?? 'No se pudo subir el ícono.') : 'Error al subir ícono.').toString(),
          esError: true,
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _subiendoIcono = false);
      _mostrarSnack('Error al seleccionar ícono: $e', esError: true);
    }
  }

  List<String> get _paisesDisponibles {
    final setPaises = <String>{};
    for (final u in _ubicaciones) {
      final p = (u['pais'] ?? '').toString().trim();
      if (p.isNotEmpty) setPaises.add(p);
    }
    final lista = setPaises.toList()..sort();
    return ['Todos', ...lista];
  }

  List<String> get _estadosDisponibles {
    final setEstados = <String>{};
    for (final u in _ubicaciones) {
      final p = (u['pais'] ?? '').toString().trim();
      final e = (u['estado'] ?? '').toString().trim();
      if (e.isEmpty) continue;
      if (_filtroPais == 'Todos' || p == _filtroPais) {
        setEstados.add(e);
      }
    }
    final lista = setEstados.toList()..sort();
    return ['Todos', ...lista];
  }

  List get _ubicacionesFiltradas {
    final q = _busquedaCtrl.text.trim().toLowerCase();
    return _ubicaciones.where((u) {
      final p = (u['pais'] ?? '').toString();
      final e = (u['estado'] ?? '').toString();
      final c = (u['ciudad'] ?? '').toString();

      if (_filtroPais != 'Todos' && p != _filtroPais) return false;
      if (_filtroEstado != 'Todos' && e != _filtroEstado) return false;
      if (q.isNotEmpty) {
        final match = p.toLowerCase().contains(q) ||
            e.toLowerCase().contains(q) ||
            c.toLowerCase().contains(q);
        if (!match) return false;
      }
      return true;
    }).toList();
  }

  Map _agruparPorPais(List lista) {
    final mapa = {};
    for (final u in lista) {
      final pais = (u['pais'] ?? 'Sin País').toString().trim();
      if (!mapa.containsKey(pais)) {
        mapa[pais] = [];
      }
      (mapa[pais] as List).add(u);
    }
    final clavesOrdenadas = mapa.keys.map((e) => e.toString()).toList()..sort();
    final resultado = {};
    for (final k in clavesOrdenadas) {
      resultado[k] = mapa[k];
    }
    return resultado;
  }

  Future<void> _precargarVenezuela() async {
    setState(() => _precargandoVe = true);
    final res = await ApiService.precargarVenezuelaMaster(_masterId);
    if (!mounted) return;
    setState(() => _precargandoVe = false);

    if (res is Map && res['status'] == 'success') {
      _mostrarSnack((res['mensaje'] ?? 'Catálogo de Venezuela cargado.').toString());
      await _cargarTodo();
    } else {
      _mostrarSnack(
        (res is Map ? res['mensaje'] : 'No se pudo precargar Venezuela.').toString(),
        esError: true,
      );
    }
  }

  Future<void> _toggleEstadoUbicacion(Map item, bool nuevoValor) async {
    final id = int.tryParse((item['id'] ?? '0').toString()) ?? 0;
    if (id <= 0) return;

    setState(() => item['activo'] = nuevoValor ? 1 : 0);
    final res = await ApiService.cambiarEstadoUbicacionMaster(_masterId, id, nuevoValor);
    if (!mounted) return;

    if (res is Map && res['status'] == 'success') {
      _mostrarSnack((res['mensaje'] ?? 'Actualizado.').toString());
    } else {
      setState(() => item['activo'] = nuevoValor ? 0 : 1);
      _mostrarSnack('No se pudo actualizar el estado.', esError: true);
    }
  }

  Future<void> _eliminarUbicacion(Map item) async {
    final id = int.tryParse((item['id'] ?? '0').toString()) ?? 0;
    if (id <= 0) return;

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar ubicación'),
        content: Text(
          '¿Seguro que deseas eliminar "${item['ciudad']}, ${item['estado']} (${item['pais']})"?\n'
          'Los médicos que ya tengan sedes allí conservarán su registro histórico.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade700, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmar != true) return;
    final res = await ApiService.eliminarUbicacionMaster(_masterId, id);
    if (!mounted) return;
    if (res is Map && res['status'] == 'success') {
      _mostrarSnack((res['mensaje'] ?? 'Ubicación eliminada.').toString());
      await _cargarTodo();
    } else {
      _mostrarSnack('No se pudo eliminar la ubicación.', esError: true);
    }
  }

  Future<void> _abrirModalUbicacion({Map? existente, String? paisPreseleccionado}) async {
    final tema = AppThemeController.instance;
    final esEdicion = existente != null;

    String banderaInicial = (existente?['bandera'] ?? '🇻🇪').toString();
    String codigoInicial = (existente?['codigo_pais'] ?? '+58').toString();
    final paisInicial = (existente?['pais'] ?? paisPreseleccionado ?? 'Venezuela').toString();

    if (!esEdicion && paisPreseleccionado != null) {
      Map ref = {};
      for (final u in _ubicaciones) {
        if ((u['pais'] ?? '').toString().toLowerCase() == paisPreseleccionado.toLowerCase()) {
          ref = u as Map;
          break;
        }
      }
      if (ref.isNotEmpty) {
        banderaInicial = (ref['bandera'] ?? '🌐').toString();
        codigoInicial = (ref['codigo_pais'] ?? '').toString();
      } else {
        banderaInicial = '🌐';
        codigoInicial = '';
      }
    }

    final paisCtrl = TextEditingController(text: paisInicial);
    final codigoCtrl = TextEditingController(text: codigoInicial);
    final banderaCtrl = TextEditingController(text: banderaInicial);
    final estadoCtrl = TextEditingController(text: (existente?['estado'] ?? '').toString());
    final ciudadCtrl = TextEditingController(text: (existente?['ciudad'] ?? '').toString());
    bool activo = existente == null ? true : (existente['activo'].toString() == '1');
    bool guardandoModal = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          return AlertDialog(
            backgroundColor: tema.surface,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            title: Text(
              esEdicion ? 'Editar Ubicación Permitida' : 'Nueva Ubicación Permitida',
              style: TextStyle(fontWeight: FontWeight.bold, color: tema.textPrimary),
            ),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        SizedBox(
                          width: 72,
                          child: TextField(
                            controller: banderaCtrl,
                            textAlign: TextAlign.center,
                            decoration: _decoracionInput(tema, 'Bandera'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: paisCtrl,
                            decoration: _decoracionInput(tema, 'País *', hint: 'Ej: Venezuela, Colombia'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 88,
                          child: TextField(
                            controller: codigoCtrl,
                            decoration: _decoracionInput(tema, 'Prefijo', hint: '+58'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: estadoCtrl,
                      decoration: _decoracionInput(tema, 'Estado / Departamento / Provincia *', hint: 'Ej: Miranda'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: ciudadCtrl,
                      decoration: _decoracionInput(tema, 'Ciudad / Municipio *', hint: 'Ej: Chacao'),
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Habilitada para Sedes de Médicos'),
                      subtitle: const Text('Aparecerá en el selector al configurar consultorios.'),
                      value: activo,
                      activeTrackColor: tema.primary,
                      onChanged: (v) => setModalState(() => activo = v),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: guardandoModal ? null : () => Navigator.pop(ctx),
                child: const Text('Cancelar'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                ),
                onPressed: guardandoModal
                    ? null
                    : () async {
                        if (paisCtrl.text.trim().isEmpty ||
                            estadoCtrl.text.trim().isEmpty ||
                            ciudadCtrl.text.trim().isEmpty) {
                          _mostrarSnack('Completa País, Estado y Ciudad.', esError: true);
                          return;
                        }
                        setModalState(() => guardandoModal = true);
                        final paisGuardado = paisCtrl.text.trim();
                        final payload = {
                          if (esEdicion) 'id': existente['id'],
                          'pais': paisGuardado,
                          'codigo_pais': codigoCtrl.text.trim(),
                          'bandera': banderaCtrl.text.trim(),
                          'estado': estadoCtrl.text.trim(),
                          'ciudad': ciudadCtrl.text.trim(),
                          'activo': activo ? 1 : 0,
                        };
                        final res = await ApiService.guardarUbicacionMaster(_masterId, payload);
                        if (!mounted) return;
                        if (res is Map && res['status'] == 'success') {
                          _paisesExpandidos.add(paisGuardado);
                          if (ctx.mounted) Navigator.pop(ctx);
                          _mostrarSnack((res['mensaje'] ?? 'Ubicación guardada.').toString());
                          await _cargarTodo();
                        } else {
                          setModalState(() => guardandoModal = false);
                          _mostrarSnack(
                            (res is Map ? res['mensaje'] : 'Error al guardar ubicación.').toString(),
                            esError: true,
                          );
                        }
                      },
                child: Text(guardandoModal ? 'Guardando...' : 'Guardar Ubicación'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _guardarAjustesOperativos() async {
    setState(() => _guardandoOperativos = true);
    final payload = {
      'plataforma_nombre': _nombrePlataformaCtrl.text.trim(),
      'plataforma_tagline': _taglineCtrl.text.trim(),
      'soporte_whatsapp': _soporteWhatsappCtrl.text.trim(),
      'soporte_email': _soporteEmailCtrl.text.trim(),
      'otp_expiracion_minutos': _otpMinutosCtrl.text.trim(),
      'url_terminos': _urlTerminosCtrl.text.trim(),
      'url_privacidad': _urlPrivacidadCtrl.text.trim(),
      'registro_medicos_activo': _registroMedicosActivo ? '1' : '0',
      'registro_pacientes_activo': _registroPacientesActivo ? '1' : '0',
      'aprobacion_manual_medicos': _aprobacionManualMedicos ? '1' : '0',
      'modo_mantenimiento': _modoMantenimiento ? '1' : '0',
      'mensaje_mantenimiento': _mensajeMantenimientoCtrl.text.trim(),
    };
    final res = await ApiService.guardarAjustesOperativosMaster(_masterId, payload);
    if (!mounted) return;
    setState(() => _guardandoOperativos = false);

    if (res is Map && res['status'] == 'success') {
      _mostrarSnack((res['mensaje'] ?? 'Ajustes operativos guardados.').toString());
    } else {
      _mostrarSnack(
        (res is Map ? res['mensaje'] : 'Error al guardar ajustes operativos.').toString(),
        esError: true,
      );
    }
  }

  Future<void> _guardarConfiguracionIa() async {
    setState(() => _guardandoIa = true);
    final payload = {
      'ia_activa': _iaActiva ? '1' : '0',
      'ia_proveedor_transcripcion': _proveedorTranscripcion,
      'gemini_api_key': _geminiApiKeyCtrl.text.trim(),
      'gemini_modelo': _geminiModeloCtrl.text.trim().isNotEmpty
          ? _geminiModeloCtrl.text.trim()
          : 'gemini-2.5-flash',
      'groq_api_key': _groqApiKeyCtrl.text.trim(),
      'groq_modelo': _groqModeloCtrl.text.trim().isNotEmpty
          ? _groqModeloCtrl.text.trim()
          : 'whisper-large-v3-turbo',
    };
    final res = await ApiService.guardarAjustesOperativosMaster(_masterId, payload);
    if (!mounted) return;
    setState(() => _guardandoIa = false);

    if (res is Map && res['status'] == 'success') {
      _mostrarSnack((res['mensaje'] ?? 'Credenciales de Inteligencia Artificial guardadas.').toString());
    } else {
      _mostrarSnack(
        (res is Map ? res['mensaje'] : 'Error al guardar configuración de IA.').toString(),
        esError: true,
      );
    }
  }

  void _mostrarSnack(String mensaje, {bool esError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensaje),
        backgroundColor: esError ? Colors.red.shade700 : Colors.green.shade700,
      ),
    );
  }

  InputDecoration _decoracionInput(AppThemeController tema, String label, {String? hint, Widget? suffixIcon}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      suffixIcon: suffixIcon,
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
        _construirBloqueInteligenciaArtificial(tema, esEscritorio),
        const SizedBox(height: 20),
        _construirBloqueCoberturaGeografica(tema, esEscritorio),
        const SizedBox(height: 20),
        _construirBloqueAjustesOperativos(tema, esEscritorio),
      ],
    );
  }

  Widget _construirBloqueInteligenciaArtificial(AppThemeController tema, bool esEscritorio) {
    final geminiConfigurada = _geminiApiKeyCtrl.text.trim().isNotEmpty;
    final groqConfigurada = _groqApiKeyCtrl.text.trim().isNotEmpty;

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
            runSpacing: 12,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    backgroundColor: tema.primary.withValues(alpha: 0.12),
                    child: Icon(Icons.auto_awesome_rounded, color: tema.primary),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Inteligencia Artificial (Gemini & Groq)',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: tema.textPrimary),
                      ),
                      Text(
                        'Gestiona las API Keys desde la base de datos sin editar código ni variables de entorno.',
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
                onPressed: _guardandoIa ? null : _guardarConfiguracionIa,
                icon: _guardandoIa
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.vpn_key_outlined, size: 18),
                label: Text(
                  _guardandoIa ? 'Guardando IA...' : 'Guardar Claves IA',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              _badgeConteo(
                tema,
                geminiConfigurada ? 'Gemini API: Configurada' : 'Gemini API: Sin clave',
                destacar: geminiConfigurada,
              ),
              _badgeConteo(
                tema,
                groqConfigurada ? 'Groq Whisper: Configurada' : 'Groq Whisper: Sin clave',
                destacar: groqConfigurada,
              ),
              _badgeConteo(
                tema,
                'Motor de voz activo: ${_proveedorTranscripcion.toUpperCase()}',
                destacar: _iaActiva,
              ),
            ],
          ),
          const SizedBox(height: 14),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: tema.background,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: tema.borderSoft),
            ),
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Habilitar Funciones de Inteligencia Artificial en la Plataforma'),
              subtitle: const Text(
                'Activa el dictado por voz médico, refinamiento clínico y extracción inteligente de documentos.',
              ),
              value: _iaActiva,
              activeTrackColor: tema.primary,
              onChanged: (v) => setState(() => _iaActiva = v),
            ),
          ),
          const SizedBox(height: 14),

          if (esEscritorio)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _construirTarjetaGemini(tema)),
                const SizedBox(width: 14),
                Expanded(child: _construirTarjetaGroq(tema)),
              ],
            )
          else ...[
            _construirTarjetaGemini(tema),
            const SizedBox(height: 12),
            _construirTarjetaGroq(tema),
          ],
        ],
      ),
    );
  }

  Widget _construirTarjetaGemini(AppThemeController tema) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.psychology_alt_outlined, color: tema.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Google Gemini (Análisis Clínico y PDF)',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: tema.textPrimary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Refinamiento de historias médicas, sugerencias clínicas y parsing de informes.',
            style: TextStyle(fontSize: 12, color: tema.textSecondary),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _geminiApiKeyCtrl,
            obscureText: !_mostrarGeminiKey,
            onChanged: (_) => setState(() {}),
            decoration: _decoracionInput(
              tema,
              'Gemini API Key (AIza...)',
              hint: 'Pega aquí tu clave de Google AI Studio',
              suffixIcon: IconButton(
                tooltip: _mostrarGeminiKey ? 'Ocultar clave' : 'Mostrar clave',
                icon: Icon(
                  _mostrarGeminiKey ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  size: 19,
                ),
                onPressed: () => setState(() => _mostrarGeminiKey = !_mostrarGeminiKey),
              ),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _geminiModeloCtrl,
            decoration: _decoracionInput(
              tema,
              'Modelo Gemini',
              hint: 'gemini-2.5-flash',
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirTarjetaGroq(AppThemeController tema) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.mic_none_rounded, color: tema.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Groq Cloud (Transcripción de Audio Whisper)',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: tema.textPrimary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Transcripción ultrarrápida de notas de voz médicas y grabaciones offline.',
            style: TextStyle(fontSize: 12, color: tema.textSecondary),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _groqApiKeyCtrl,
            obscureText: !_mostrarGroqKey,
            onChanged: (_) => setState(() {}),
            decoration: _decoracionInput(
              tema,
              'Groq API Key (gsk_...)',
              hint: 'Pega aquí tu clave de console.groq.com',
              suffixIcon: IconButton(
                tooltip: _mostrarGroqKey ? 'Ocultar clave' : 'Mostrar clave',
                icon: Icon(
                  _mostrarGroqKey ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  size: 19,
                ),
                onPressed: () => setState(() => _mostrarGroqKey = !_mostrarGroqKey),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _groqModeloCtrl,
                  decoration: _decoracionInput(
                    tema,
                    'Modelo Whisper',
                    hint: 'whisper-large-v3-turbo',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: DropdownButtonFormField<String>(
                  initialValue: _proveedorTranscripcion,
                  decoration: _decoracionInput(tema, 'Motor Voz'),
                  items: const [
                    DropdownMenuItem(value: 'groq', child: Text('Groq')),
                    DropdownMenuItem(value: 'gemini', child: Text('Gemini')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _proveedorTranscripcion = v);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _construirBloqueCoberturaGeografica(AppThemeController tema, bool esEscritorio) {
    final filtradas = _ubicacionesFiltradas;
    final agrupadasPorPais = _agruparPorPais(filtradas);
    final paisesEntradas = agrupadasPorPais.entries.toList();

    final activasCount = _ubicaciones.where((u) => u['activo'].toString() == '1').length;
    final paisesCount = _paisesDisponibles.length - 1;
    final estadosCount = _estadosDisponibles.length - 1;
    final hayFiltroActivo = _filtroPais != 'Todos' ||
        _filtroEstado != 'Todos' ||
        _busquedaCtrl.text.trim().isNotEmpty;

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
            runSpacing: 12,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    backgroundColor: tema.primary.withValues(alpha: 0.12),
                    child: Icon(Icons.public_rounded, color: tema.primary),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Cobertura Geográfica Permitida (Sedes de Atención)',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: tema.textPrimary),
                      ),
                      Text(
                        'Haz clic sobre cada país para desplegar o contraer sus ciudades habilitadas.',
                        style: TextStyle(fontSize: 12, color: tema.textSecondary),
                      ),
                    ],
                  ),
                ],
              ),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: tema.primary,
                      side: BorderSide(color: tema.primary),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: _precargandoVe ? null : _precargarVenezuela,
                    icon: _precargandoVe
                        ? SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: tema.primary))
                        : const Icon(Icons.bolt_rounded, size: 18),
                    label: const Text('Precargar Venezuela'),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tema.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () => _abrirModalUbicacion(),
                    icon: const Icon(Icons.add_location_alt_outlined, size: 18),
                    label: const Text('Agregar País / Ciudad', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              _chipResumen(tema, Icons.flag_outlined, '$paisesCount País(es)'),
              _chipResumen(tema, Icons.map_outlined, '$estadosCount Estado(s)'),
              _chipResumen(tema, Icons.location_city_outlined, '$activasCount / ${_ubicaciones.length} Ciudades Activas'),
              _chipResumen(tema, Icons.medical_services_outlined, '$_totalMedicosRed Médicos en Red'),
            ],
          ),
          const SizedBox(height: 16),

          if (esEscritorio)
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<String>(
                    initialValue: _paisesDisponibles.contains(_filtroPais) ? _filtroPais : 'Todos',
                    decoration: _decoracionInput(tema, 'Filtrar por País'),
                    items: _paisesDisponibles
                        .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setState(() {
                          _filtroPais = v;
                          _filtroEstado = 'Todos';
                          if (v != 'Todos') _paisesExpandidos.add(v);
                        });
                      }
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<String>(
                    initialValue: _estadosDisponibles.contains(_filtroEstado) ? _filtroEstado : 'Todos',
                    decoration: _decoracionInput(tema, 'Filtrar por Estado / Región'),
                    items: _estadosDisponibles
                        .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _filtroEstado = v);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _busquedaCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: _decoracionInput(tema, 'Buscar ciudad, estado o país...'),
                  ),
                ),
              ],
            )
          else ...[
            DropdownButtonFormField<String>(
              initialValue: _paisesDisponibles.contains(_filtroPais) ? _filtroPais : 'Todos',
              decoration: _decoracionInput(tema, 'Filtrar por País'),
              items: _paisesDisponibles.map((p) => DropdownMenuItem(value: p, child: Text(p))).toList(),
              onChanged: (v) {
                if (v != null) {
                  setState(() {
                    _filtroPais = v;
                    _filtroEstado = 'Todos';
                    if (v != 'Todos') _paisesExpandidos.add(v);
                  });
                }
              },
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _estadosDisponibles.contains(_filtroEstado) ? _filtroEstado : 'Todos',
              decoration: _decoracionInput(tema, 'Filtrar por Estado'),
              items: _estadosDisponibles.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
              onChanged: (v) {
                if (v != null) setState(() => _filtroEstado = v);
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _busquedaCtrl,
              onChanged: (_) => setState(() {}),
              decoration: _decoracionInput(tema, 'Buscar ciudad...'),
            ),
          ],
          const SizedBox(height: 16),

          if (paisesEntradas.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
              decoration: BoxDecoration(
                color: tema.background,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: tema.borderSoft),
              ),
              child: Text(
                'No hay ubicaciones configuradas con ese criterio. Usa "Precargar Venezuela" o "Agregar País / Ciudad".',
                textAlign: TextAlign.center,
                style: TextStyle(color: tema.textSecondary, fontSize: 13),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: paisesEntradas.length,
              separatorBuilder: (context, index) => const SizedBox(height: 8),
              itemBuilder: (_, idxPais) {
                final entry = paisesEntradas[idxPais];
                final nombrePais = entry.key.toString();
                final ciudadesPais = entry.value as List;

                final primera = ciudadesPais.first as Map;
                final bandera = (primera['bandera'] ?? '🌐').toString();
                final codigoPais = (primera['codigo_pais'] ?? '').toString();
                final medPais = int.tryParse((primera['medicos_pais'] ?? '0').toString()) ?? 0;
                final ciudadesActivasPais =
                    ciudadesPais.where((u) => u['activo'].toString() == '1').length;
                final estadosUnicosPais = ciudadesPais
                    .map((u) => (u['estado'] ?? '').toString().trim())
                    .where((e) => e.isNotEmpty)
                    .toSet()
                    .length;

                final estaExpandido = hayFiltroActivo || _paisesExpandidos.contains(nombrePais);

                return Container(
                  decoration: BoxDecoration(
                    color: tema.background,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: estaExpandido ? tema.primary.withValues(alpha: 0.45) : tema.borderSoft,
                      width: estaExpandido ? 1.3 : 1,
                    ),
                  ),
                  child: Theme(
                    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      key: PageStorageKey('pais_acordeon_${nombrePais}_$estaExpandido'),
                      initiallyExpanded: estaExpandido,
                      onExpansionChanged: (abierto) {
                        setState(() {
                          if (abierto) {
                            _paisesExpandidos.add(nombrePais);
                          } else {
                            _paisesExpandidos.remove(nombrePais);
                          }
                        });
                      },
                      tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      childrenPadding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                      leading: Text(bandera, style: const TextStyle(fontSize: 26)),
                      title: Row(
                        children: [
                          Flexible(
                            child: Text(
                              nombrePais,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: tema.textPrimary,
                              ),
                            ),
                          ),
                          if (codigoPais.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: tema.surface,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: tema.borderSoft),
                              ),
                              child: Text(
                                codigoPais,
                                style: TextStyle(fontSize: 11, color: tema.textSecondary, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ],
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            _badgeConteo(
                              tema,
                              '$ciudadesActivasPais / ${ciudadesPais.length} ciudades activas',
                              destacar: ciudadesActivasPais > 0,
                            ),
                            _badgeConteo(tema, '$estadosUnicosPais estado(s)', destacar: false),
                            _badgeConteo(tema, '$medPais méd. en país', destacar: medPais > 0),
                          ],
                        ),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Agregar ciudad en $nombrePais',
                            icon: Icon(Icons.add_circle_outline, color: tema.primary),
                            onPressed: () => _abrirModalUbicacion(paisPreseleccionado: nombrePais),
                          ),
                          Icon(
                            estaExpandido ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                            color: tema.primary,
                          ),
                        ],
                      ),
                      children: [
                        Divider(height: 12, color: tema.borderSoft),
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: ciudadesPais.length,
                          separatorBuilder: (context, index) => const SizedBox(height: 8),
                          itemBuilder: (_, idxCiudad) {
                            final u = ciudadesPais[idxCiudad] as Map;
                            final activa = u['activo'].toString() == '1';
                            final medCiudad = int.tryParse((u['medicos_ciudad'] ?? '0').toString()) ?? 0;
                            final medEstado = int.tryParse((u['medicos_estado'] ?? '0').toString()) ?? 0;

                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                              decoration: BoxDecoration(
                                color: tema.surface,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: activa ? tema.borderSoft : Colors.red.withValues(alpha: 0.25),
                                ),
                              ),
                              child: Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 12,
                                runSpacing: 8,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.location_on_outlined,
                                        size: 18,
                                        color: activa ? tema.primary : tema.textSecondary,
                                      ),
                                      const SizedBox(width: 8),
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${u['ciudad']}',
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 14,
                                              color: activa ? tema.textPrimary : tema.textSecondary,
                                            ),
                                          ),
                                          Text(
                                            '${u['estado']}',
                                            style: TextStyle(fontSize: 12, color: tema.textSecondary),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),

                                  Wrap(
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      _badgeConteo(tema, 'Ciudad: $medCiudad méd.', destacar: medCiudad > 0),
                                      _badgeConteo(tema, 'Estado: $medEstado', destacar: false),
                                      Switch(
                                        value: activa,
                                        activeTrackColor: tema.primary,
                                        onChanged: (v) => _toggleEstadoUbicacion(u, v),
                                      ),
                                      IconButton(
                                        tooltip: 'Editar ubicación',
                                        icon: Icon(Icons.edit_outlined, size: 18, color: tema.primary),
                                        onPressed: () => _abrirModalUbicacion(existente: u),
                                      ),
                                      IconButton(
                                        tooltip: 'Eliminar ubicación',
                                        icon: Icon(Icons.delete_outline, size: 18, color: Colors.red.shade700),
                                        onPressed: () => _eliminarUbicacion(u),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _construirBloqueAjustesOperativos(AppThemeController tema, bool esEscritorio) {
    ImageProvider? iconoProvider;
    if (_iconoBytesLocal != null) {
      iconoProvider = MemoryImage(_iconoBytesLocal!);
    } else if (_iconoUrlActual.isNotEmpty) {
      iconoProvider = NetworkImage(_iconoUrlActual);
    }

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
            runSpacing: 12,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    backgroundColor: tema.primary.withValues(alpha: 0.12),
                    child: Icon(Icons.tune_rounded, color: tema.primary),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Identidad, Soporte y Control de Acceso Global',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: tema.textPrimary),
                      ),
                      Text(
                        'Parámetros operativos del sistema y canales de soporte institucional.',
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
                onPressed: _guardandoOperativos ? null : _guardarAjustesOperativos,
                icon: _guardandoOperativos
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.save_outlined, size: 18),
                label: Text(
                  _guardandoOperativos ? 'Guardando...' : 'Guardar Ajustes',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Sub-bloque de Identidad: Ícono de la Plataforma
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: tema.background,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: tema.borderSoft),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 14,
              runSpacing: 10,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: tema.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: tema.primary.withValues(alpha: 0.35), width: 1.5),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: iconoProvider != null
                            ? Image(
                                image: iconoProvider,
                                width: 60,
                                height: 60,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Icon(
                                  Icons.medical_services_rounded,
                                  color: tema.primary,
                                  size: 30,
                                ),
                              )
                            : Icon(
                                Icons.medical_services_rounded,
                                color: tema.primary,
                                size: 30,
                              ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Ícono de la Plataforma (Identidad)',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: tema.textPrimary),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'PNG o JPG cuadrado (recomendado 512x512 o 1024x1024 px).',
                          style: TextStyle(fontSize: 12, color: tema.textSecondary),
                        ),
                      ],
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tema.primaryDark,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: _subiendoIcono ? null : _seleccionarYSubirIconoPlataforma,
                  icon: _subiendoIcono
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.upload_rounded, size: 18),
                  label: Text(_subiendoIcono ? 'Subiendo ícono...' : 'Cambiar Ícono'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          if (esEscritorio)
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _nombrePlataformaCtrl,
                    decoration: _decoracionInput(tema, 'Nombre de la Plataforma', hint: 'GinevApp'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _taglineCtrl,
                    decoration: _decoracionInput(tema, 'Lema / Descripción Corta', hint: 'Ecosistema Médico Digital'),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 180,
                  child: TextField(
                    controller: _otpMinutosCtrl,
                    keyboardType: TextInputType.number,
                    decoration: _decoracionInput(tema, 'Expiración OTP (min)', hint: '10'),
                  ),
                ),
              ],
            )
          else ...[
            TextField(
              controller: _nombrePlataformaCtrl,
              decoration: _decoracionInput(tema, 'Nombre de la Plataforma'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _taglineCtrl,
              decoration: _decoracionInput(tema, 'Lema / Descripción Corta'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _otpMinutosCtrl,
              keyboardType: TextInputType.number,
              decoration: _decoracionInput(tema, 'Expiración OTP (minutos)'),
            ),
          ],
          const SizedBox(height: 12),

          if (esEscritorio)
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _soporteWhatsappCtrl,
                    decoration: _decoracionInput(tema, 'WhatsApp de Soporte Técnico', hint: '584121234567'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _soporteEmailCtrl,
                    decoration: _decoracionInput(tema, 'Correo de Soporte', hint: 'soporte@ginevapp.com'),
                  ),
                ),
              ],
            )
          else ...[
            TextField(
              controller: _soporteWhatsappCtrl,
              decoration: _decoracionInput(tema, 'WhatsApp de Soporte Técnico'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _soporteEmailCtrl,
              decoration: _decoracionInput(tema, 'Correo de Soporte'),
            ),
          ],
          const SizedBox(height: 12),

          if (esEscritorio)
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _urlTerminosCtrl,
                    decoration: _decoracionInput(tema, 'URL Términos y Condiciones', hint: 'https://ginevapp.com/terminos'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _urlPrivacidadCtrl,
                    decoration: _decoracionInput(tema, 'URL Políticas de Privacidad', hint: 'https://ginevapp.com/privacidad'),
                  ),
                ),
              ],
            )
          else ...[
            TextField(
              controller: _urlTerminosCtrl,
              decoration: _decoracionInput(tema, 'URL Términos y Condiciones'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _urlPrivacidadCtrl,
              decoration: _decoracionInput(tema, 'URL Políticas de Privacidad'),
            ),
          ],
          const SizedBox(height: 16),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: tema.background,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: tema.borderSoft),
            ),
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Permitir auto-registro público de Médicos'),
                  subtitle: const Text('Habilita el formulario de solicitud de ingreso para especialistas.'),
                  value: _registroMedicosActivo,
                  activeTrackColor: tema.primary,
                  onChanged: (v) => setState(() => _registroMedicosActivo = v),
                ),
                Divider(height: 1, color: tema.borderSoft),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Requerir aprobación manual del Master Admin para nuevos médicos'),
                  subtitle: const Text('Los médicos quedan en estado "pendiente" hasta ser verificados.'),
                  value: _aprobacionManualMedicos,
                  activeTrackColor: tema.primary,
                  onChanged: (v) => setState(() => _aprobacionManualMedicos = v),
                ),
                Divider(height: 1, color: tema.borderSoft),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Permitir auto-registro de Pacientes'),
                  subtitle: const Text('Permite que pacientes nuevos creen su cuenta desde el portal o Biolink.'),
                  value: _registroPacientesActivo,
                  activeTrackColor: tema.primary,
                  onChanged: (v) => setState(() => _registroPacientesActivo = v),
                ),
                Divider(height: 1, color: tema.borderSoft),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Modo Mantenimiento de la Plataforma',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: _modoMantenimiento ? Colors.red.shade700 : tema.textPrimary,
                    ),
                  ),
                  subtitle: const Text('Bloquea temporalmente el acceso operativo mientras realizas actualizaciones.'),
                  value: _modoMantenimiento,
                  activeTrackColor: Colors.red.shade700,
                  onChanged: (v) => setState(() => _modoMantenimiento = v),
                ),
                if (_modoMantenimiento) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: _mensajeMantenimientoCtrl,
                    decoration: _decoracionInput(
                      tema,
                      'Mensaje visible durante mantenimiento',
                      hint: 'Estamos realizando mejoras en la plataforma. Volvemos en breve.',
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chipResumen(AppThemeController tema, IconData icono, String texto) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: tema.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icono, size: 15, color: tema.primary),
          const SizedBox(width: 6),
          Text(texto, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: tema.textPrimary)),
        ],
      ),
    );
  }

  Widget _badgeConteo(AppThemeController tema, String texto, {required bool destacar}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: destacar ? tema.primary.withValues(alpha: 0.14) : tema.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: destacar ? tema.primary.withValues(alpha: 0.4) : tema.borderSoft),
      ),
      child: Text(
        texto,
        style: TextStyle(
          fontSize: 11,
          fontWeight: destacar ? FontWeight.bold : FontWeight.w500,
          color: destacar ? tema.primary : tema.textSecondary,
        ),
      ),
    );
  }
}
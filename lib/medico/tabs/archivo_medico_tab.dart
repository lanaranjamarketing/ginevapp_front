import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:sqflite/sqflite.dart';
import '../../core/api_service.dart';
import '../../core/connectivity_service.dart';
import '../../core/local_file_storage_service.dart';
import '../../core/offline_database_service.dart';
import '../../core/offline_sync_service.dart';
import '../../core/theme_service.dart';
import '../documentos/visor_documento_pdf.dart';
import '../formularios/examen_estudio_form.dart';
import '../formularios/historia_clinica_form.dart';

class ArchivoMedicoTab extends StatefulWidget {
  final Map usuario;
  final Map? pacienteInicial;
  final Map? citaInicial;
  final String? estatusInicial;
  final bool soloVerHistorialPaciente;
  final VoidCallback? onConsultaGuardada;

  const ArchivoMedicoTab({
    super.key,
    required this.usuario,
    this.pacienteInicial,
    this.citaInicial,
    this.estatusInicial,
    this.soloVerHistorialPaciente = false,
    this.onConsultaGuardada,
  });

  @override
  State createState() => _ArchivoMedicoTabState();
}

class _ArchivoMedicoTabState extends State<ArchivoMedicoTab> {
  bool _cargando = true;
  bool _modoOfflineActivo = false;
  List _historiasCompletadas = [];
  List _examenesIndependientes = [];
  List _pacientes = [];
  double _tasaBcv = 1.0;

  String _filtroTipoArchivo = 'todos';

  final _buscadorCtrl = TextEditingController();
  int _filtroPacienteId = 0;
  String _filtroEstatus = 'todos';
  DateTime? _fechaDesde;
  DateTime? _fechaHasta;
  String _ordenamiento = 'fecha_desc';

  int _paginaActual = 1;
  int _itemsPorPagina = 10;

  Map<String, dynamic>? _pacienteEnConsulta;
  int _citaIdEnConsulta = 0;
  double _montoEnConsulta = 0.0;

  int get _medicoId {
    final uid = int.tryParse((widget.usuario['user_id'] ?? '0').toString()) ?? 0;
    if (uid > 0) return uid;
    return int.tryParse((widget.usuario['id'] ?? '0').toString()) ?? 0;
  }

  String get _claveCacheArchivo => 'archivo_medico_$_medicoId';

  @override
  void initState() {
    super.initState();
    final estInit = (widget.estatusInicial ?? '').trim().toLowerCase();
    if (estInit == 'pendiente') {
      _filtroEstatus = 'pendiente';
    } else if (estInit == 'completado' || estInit == 'completada') {
      _filtroEstatus = 'completado';
    }
    ConnectivityService.instance.addListener(_onCambioConectividad);
    _inicializar();
  }

  @override
  void dispose() {
    ConnectivityService.instance.removeListener(_onCambioConectividad);
    _buscadorCtrl.dispose();
    super.dispose();
  }

  void _onCambioConectividad() {
    if (!mounted) return;
    final online = ConnectivityService.instance.isOnline;
    if (_modoOfflineActivo != !online) {
      setState(() {
        _modoOfflineActivo = !online;
      });
    }
    if (online) {
      unawaited(_cargarDatos(silencioso: true));
    }
  }

  String _resolverUrlCompleta(String rawUrl) {
    final clean = rawUrl.trim();
    if (clean.isEmpty) return '';
    if (clean.startsWith('http://') || clean.startsWith('https://')) {
      return clean;
    }
    final baseSinApi = ApiService.baseUrl.replaceAll(RegExp(r'/api/?$'), '');
    if (clean.startsWith('/')) {
      return '$baseSinApi$clean';
    }
    return '$baseSinApi/$clean';
  }

  dynamic _abrirDocumentoConCacheOffline({
    required String urlRemota,
    required int pacienteId,
    required String tipoDocumento,
    String? referenciaId,
  }) async {
    final limpio = urlRemota.trim();
    if (limpio.isEmpty) return;

    if (kIsWeb) {
      VisorDocumentoPdf.abrirDocumento(context, limpio);
      return;
    }

    final rutaLocalExistente =
        await LocalFileStorageService.instance.obtenerRutaLocalSiExiste(limpio);

    final online = await ConnectivityService.instance.verificarConexionReal();

    if (!online) {
      if (rutaLocalExistente != null) {
        final abierto =
            await LocalFileStorageService.instance.abrirArchivoLocal(rutaLocalExistente);
        if (!abierto && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: Colors.red.shade700,
              content: const Text('No se pudo abrir el archivo guardado localmente.'),
            ),
          );
        }
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.orange.shade800,
            content: const Text(
              'Sin conexión a internet y este documento aún no ha sido descargado en el dispositivo.',
            ),
          ),
        );
      }
      return;
    }

    if (rutaLocalExistente != null) {
      await LocalFileStorageService.instance.abrirArchivoLocal(rutaLocalExistente);
      return;
    }

    if (pacienteId > 0) {
      unawaited(
        LocalFileStorageService.instance.descargarYGuardarArchivo(
          pacienteId: pacienteId,
          urlRemota: limpio,
          tipoDocumento: tipoDocumento,
          referenciaId: referenciaId,
        ),
      );
    }
    if (!mounted) return;
    VisorDocumentoPdf.abrirDocumento(context, limpio);
  }

  List<String> _extraerUrlsArchivosExamen(Map ex) {
    final List<String> urls = [];

    void agregarUrl(dynamic valor) {
      if (valor == null) return;
      final str = valor.toString().trim();
      if (str.isEmpty) return;
      if (str.startsWith('[')) {
        try {
          final dec = jsonDecode(str);
          if (dec is List) {
            for (final item in dec) {
              agregarUrl(item);
            }
            return;
          }
        } catch (_) {}
      }
      final completa = _resolverUrlCompleta(str);
      if (completa.isNotEmpty && !urls.contains(completa)) {
        urls.add(completa);
      }
    }

    agregarUrl(ex['archivo_adjunto_url']);
    agregarUrl(ex['url_archivo']);

    final listaRaw = ex['archivos'] ?? ex['archivos_adjuntos'];
    if (listaRaw is List) {
      for (final item in listaRaw) {
        if (item is Map) {
          agregarUrl(item['url'] ?? item['archivo_url'] ?? item['path']);
        } else {
          agregarUrl(item);
        }
      }
    } else if (listaRaw is String) {
      agregarUrl(listaRaw);
    }

    return urls;
  }

  void _abrirArchivosExamen(
    String tituloEstudio,
    List<String> urls, {
    int pacienteId = 0,
    String? referenciaId,
  }) {
    if (urls.isEmpty) return;
    if (urls.length == 1) {
      _abrirDocumentoConCacheOffline(
        urlRemota: urls.first,
        pacienteId: pacienteId,
        tipoDocumento: 'examen',
        referenciaId: referenciaId,
      );
      return;
    }

    final tema = AppThemeController.instance;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: tema.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.folder_copy_outlined, color: tema.primary, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Archivos del Estudio (${urls.length})',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: tema.textPrimary),
              ),
            ),
            IconButton(
              onPressed: () => Navigator.pop(ctx),
              icon: Icon(Icons.close, size: 20, color: tema.textSecondary),
            ),
          ],
        ),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tituloEstudio,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tema.textSecondary),
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 360),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: urls.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, idx) {
                    final u = urls[idx];
                    final nombreArchivo = Uri.decodeFull(u.split('/').last.split('?').first);
                    final esPdf = nombreArchivo.toLowerCase().endsWith('.pdf');
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: tema.background,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: tema.borderSoft),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            esPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined,
                            color: tema.primary,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Archivo ${idx + 1}',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: tema.textPrimary,
                                  ),
                                ),
                                Text(
                                  nombreArchivo,
                                  style: TextStyle(fontSize: 11.5, color: tema.textSecondary),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: tema.primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            onPressed: () => _abrirDocumentoConCacheOffline(
                              urlRemota: u,
                              pacienteId: pacienteId,
                              tipoDocumento: 'examen',
                              referenciaId: '${referenciaId ?? ''}_${idx + 1}',
                            ),
                            icon: const Icon(Icons.visibility_outlined, size: 15),
                            label: const Text('Abrir', style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  dynamic _encolarEliminacionExamenOffline(int exId) async {
    if (kIsWeb) return;
    final db = await OfflineDatabaseService.instance.database as Database?;
    if (db == null) return;

    final uuidLocal = 'del_exam_${exId}_${DateTime.now().millisecondsSinceEpoch}';
    await db.insert(
      'cola_acciones_offline',
      {
        'uuid_local': uuidLocal,
        'tipo_accion': 'eliminar_examen_archivo',
        'endpoint': '/archivo/examenes/$exId?medico_id=$_medicoId',
        'metodo': 'DELETE',
        'payload_json': jsonEncode({
          'examen_id': exId,
          'medico_id': _medicoId,
        }),
        'estatus': 'pendiente_sync',
        'fecha_creacion': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    _examenesIndependientes.removeWhere(
      (item) => (int.tryParse((item['id'] ?? '0').toString()) ?? 0) == exId,
    );
    for (final h in _historiasCompletadas) {
      if (h is Map && h['examenes'] is List) {
        (h['examenes'] as List).removeWhere(
          (e) => e is Map && (int.tryParse((e['id'] ?? '0').toString()) ?? 0) == exId,
        );
      }
    }
    await _guardarCacheArchivoLocal();
    await OfflineSyncService.instance.actualizarContadorPendientes();
  }

  dynamic _confirmarYEliminarExamen(Map ex) async {
    final exId = int.tryParse((ex['id'] ?? '0').toString()) ?? 0;
    final tipo = (ex['tipo_examen'] ?? ex['tipo'] ?? 'Estudio Clínico').toString();
    if (exId <= 0) return;

    final tema = AppThemeController.instance;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: tema.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red.shade700, size: 24),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Eliminar Examen / Estudio',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Text(
          '¿Estás seguro de que deseas eliminar el estudio "$tipo"? Esta acción borrará el registro y sus archivos adjuntos.',
          style: TextStyle(fontSize: 13.5, color: tema.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.delete_outline, size: 17),
            label: const Text('Eliminar', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmar != true) return;

    final hayRed = await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed && !kIsWeb) {
      await _encolarEliminacionExamenOffline(exId);
      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.orange.shade800,
          content: const Text(
            'Sin conexión: el examen se eliminó localmente y se sincronizará al volver la señal.',
          ),
        ),
      );
      return;
    }

    try {
      final uri = Uri.parse('${ApiService.baseUrl}/archivo/examenes/$exId?medico_id=$_medicoId');
      final resp = await http.delete(uri, headers: {'Accept': 'application/json'});
      final decoded = jsonDecode(resp.body);

      if (!mounted) return;
      if (decoded is Map && decoded['status'] == 'success') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text((decoded['mensaje'] ?? 'Examen eliminado correctamente.').toString())),
        );
        await _cargarDatos();
      } else {
        final msg = decoded is Map ? decoded['mensaje'] : null;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red.shade700,
            content: Text((msg ?? 'No se pudo eliminar el examen.').toString()),
          ),
        );
      }
    } catch (e) {
      if (!kIsWeb) {
        await _encolarEliminacionExamenOffline(exId);
        if (!mounted) return;
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.orange.shade800,
            content: const Text(
              'Conexión inestable: el examen se eliminó localmente y quedó en cola de sincronización.',
            ),
          ),
        );
        return;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.red.shade700,
          content: Text('Error al eliminar: $e'),
        ),
      );
    }
  }

  double _extraerMontoCita(Map? citaMap) {
    if (citaMap == null) return 0.0;
    final raw = citaMap['total_usd'] ?? citaMap['monto_usd'] ?? citaMap['monto'] ?? citaMap['precio'] ?? 0;
    return double.tryParse(raw.toString()) ?? 0.0;
  }

  bool _esConsultaCompletada(Map h) {
    final est = (h['estado_historia'] ?? h['estatus'] ?? h['estado_cita'] ?? 'completada')
        .toString()
        .trim()
        .toLowerCase();
    return est == 'completada' || est == 'completado' || est == 'consulta terminada';
  }

  DateTime? _parsearFechaRegistro(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty) return null;
    final soloFecha = clean.split(' ').first.split('T').first;
    final iso = DateTime.tryParse(soloFecha);
    if (iso != null) return DateTime(iso.year, iso.month, iso.day);

    final partes = soloFecha.split('/');
    if (partes.length == 3) {
      final d = int.tryParse(partes[0]);
      final m = int.tryParse(partes[1]);
      final y = int.tryParse(partes[2]);
      if (d != null && m != null && y != null) {
        return DateTime(y, m, d);
      }
    }
    return null;
  }

  String _formatearFechaCorta(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    return '$d/$m/${dt.year}';
  }

  dynamic _guardarCacheArchivoLocal() async {
    if (kIsWeb || _medicoId <= 0) return;
    try {
      final historiasSoloRemotas = _historiasCompletadas
          .where((h) => h is Map && h['_pendiente_sync'] != true)
          .toList();

      await OfflineDatabaseService.instance.guardarSnapshotGenerico(
        tabla: 'cache_citas',
        registro: {
          'clave': _claveCacheArchivo,
          'usuario_id': _medicoId,
          'rol': 'medico_archivo',
          'datos_json': jsonEncode({
            'historias_completadas': historiasSoloRemotas,
            'examenes_independientes': _examenesIndependientes,
            'pacientes': _pacientes,
            'tasa_bcv': _tasaBcv,
          }),
          'ultima_actualizacion': DateTime.now().toIso8601String(),
        },
      );
    } catch (_) {}
  }

  Future<List> _obtenerHistoriasPendientesColaLocal() async {
    if (kIsWeb || _medicoId <= 0) return [];
    try {
      final db = await OfflineDatabaseService.instance.database as Database?;
      if (db == null) return [];

      final filas = await db.query(
        'cola_historias_dia',
        where: "medico_id = ? AND estatus IN ('pendiente_sync', 'error')",
        whereArgs: [_medicoId],
        orderBy: 'fecha_creacion DESC, id DESC',
      );

      final List pendientes = [];
      for (final fila in filas) {
        final payloadRaw = (fila['payload_json'] ?? '{}').toString();
        Map<String, dynamic> payload = {};
        try {
          payload = Map<String, dynamic>.from(jsonDecode(payloadRaw) as Map);
        } catch (_) {}

        final pacId = int.tryParse((fila['paciente_id'] ?? payload['paciente_id'] ?? '0').toString()) ?? 0;
        final pacNombreFull = (fila['paciente_nombre'] ?? payload['paciente_nombre'] ?? '').toString().trim();

        Map? pacInfo;
        for (final p in _pacientes) {
          if (p is Map && (int.tryParse((p['user_id'] ?? p['id'] ?? '0').toString()) ?? 0) == pacId) {
            pacInfo = p;
            break;
          }
        }

        final nombreFinal = pacNombreFull.isNotEmpty
            ? pacNombreFull
            : '${pacInfo?['nombre'] ?? 'Paciente'} ${pacInfo?['apellido'] ?? ''}'.trim();

        pendientes.add({
          ...payload,
          'id': fila['id'],
          'uuid_local': fila['uuid_local'],
          'medico_id': _medicoId,
          'paciente_id': pacId,
          'paciente_nombre': nombreFinal,
          'paciente_apellido': '',
          'cedula': pacInfo?['cedula'] ?? payload['cedula'] ?? 'N/D',
          'whatsapp': pacInfo?['whatsapp'] ?? payload['whatsapp'] ?? 'N/D',
          'fecha_registro': (fila['fecha_creacion'] ?? DateTime.now().toIso8601String()).toString(),
          'estado_historia': 'completada',
          '_pendiente_sync': true,
          '_estatus_cola': fila['estatus'],
          '_mensaje_error': fila['mensaje_error'],
        });
      }
      return pendientes;
    } catch (_) {
      return [];
    }
  }

  dynamic _cargarDesdeCacheSQLite() async {
    if (kIsWeb || _medicoId <= 0) return false;
    try {
      final snap = await OfflineDatabaseService.instance.obtenerSnapshotPorClave(
        tabla: 'cache_citas',
        columnaClave: 'clave',
        valorClave: _claveCacheArchivo,
      );

      final pendientesCola = await _obtenerHistoriasPendientesColaLocal();

      if (snap == null && pendientesCola.isEmpty) {
        return false;
      }

      List historiasCache = [];
      List examenesCache = [];
      List pacientesCache = [];
      double tasaCache = _tasaBcv;

      if (snap != null && snap['datos_json'] != null) {
        final decoded = jsonDecode(snap['datos_json'].toString());
        if (decoded is Map) {
          if (decoded['historias_completadas'] is List) {
            historiasCache = List.from(decoded['historias_completadas'] as List);
          }
          if (decoded['examenes_independientes'] is List) {
            examenesCache = List.from(decoded['examenes_independientes'] as List);
          }
          if (decoded['pacientes'] is List) {
            pacientesCache = List.from(decoded['pacientes'] as List);
          }
          final t = double.tryParse((decoded['tasa_bcv'] ?? '0').toString());
          if (t != null && t > 0) tasaCache = t;
        }
      }

      if (!mounted) return true;
      setState(() {
        if (pacientesCache.isNotEmpty) _pacientes = pacientesCache;
        _tasaBcv = tasaCache;
        _historiasCompletadas = [...pendientesCola, ...historiasCache];
        _examenesIndependientes = examenesCache;
        _cargando = false;
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  dynamic _inicializar() async {
    await _cargarDatos();

    if (widget.soloVerHistorialPaciente && widget.pacienteInicial != null) {
      final pMap = Map<String, dynamic>.from(widget.pacienteInicial!);
      final pacId = int.tryParse((pMap['user_id'] ?? pMap['id'] ?? '0').toString()) ?? 0;
      if (pacId > 0) {
        final existeEnLista = _pacientes.any(
          (p) => (int.tryParse((p['user_id'] ?? p['id'] ?? '0').toString()) ?? 0) == pacId,
        );
        setState(() {
          if (!existeEnLista) {
            _pacientes.insert(0, pMap);
          }
          _filtroPacienteId = pacId;
          _filtroTipoArchivo = 'consultas';
          _paginaActual = 1;
        });
      }
      return;
    }

    final montoCita = _extraerMontoCita(widget.citaInicial);
    final procCita = (widget.citaInicial?['procedimiento'] ?? '').toString().trim();

    if (widget.pacienteInicial != null) {
      final pMap = Map<String, dynamic>.from(widget.pacienteInicial!);
      final cId = int.tryParse((widget.citaInicial?['id'] ?? widget.citaInicial?['cita_id'] ?? '0').toString()) ?? 0;
      if (montoCita > 0) {
        pMap['monto_consulta'] = montoCita;
        pMap['total_usd'] = montoCita;
      }
      if (procCita.isNotEmpty) {
        pMap['procedimiento'] = procCita;
      }
      setState(() {
        _pacienteEnConsulta = pMap;
        _citaIdEnConsulta = cId;
        _montoEnConsulta = montoCita;
      });
    } else if (widget.citaInicial != null) {
      final cMap = Map<String, dynamic>.from(widget.citaInicial!);
      final pacId = int.tryParse((cMap['paciente_id'] ?? '0').toString()) ?? 0;
      final cId = int.tryParse((cMap['id'] ?? cMap['cita_id'] ?? '0').toString()) ?? 0;
      final encontrado = _pacientes.firstWhere(
        (p) => (int.tryParse((p['user_id'] ?? p['id'] ?? '0').toString()) ?? 0) == pacId,
        orElse: () => {
          'user_id': pacId,
          'nombre': cMap['paciente_nombre'] ?? cMap['nombre'] ?? 'Paciente',
          'apellido': cMap['paciente_apellido'] ?? cMap['apellido'] ?? '',
          'cedula': cMap['cedula'] ?? cMap['paciente_cedula'] ?? '',
          'whatsapp': cMap['whatsapp'] ?? cMap['paciente_whatsapp'] ?? '',
        },
      );
      if (pacId > 0) {
        final pacConDatosCita = Map<String, dynamic>.from(encontrado as Map);
        if (montoCita > 0) {
          pacConDatosCita['monto_consulta'] = montoCita;
          pacConDatosCita['total_usd'] = montoCita;
        }
        if (procCita.isNotEmpty) {
          pacConDatosCita['procedimiento'] = procCita;
        }
        setState(() {
          _pacienteEnConsulta = pacConDatosCita;
          _citaIdEnConsulta = cId;
          _montoEnConsulta = montoCita;
        });
      }
    }
  }

  dynamic _cargarDatos({bool silencioso = false}) async {
    final teniaCache = await _cargarDesdeCacheSQLite();
    if (!teniaCache && !silencioso && mounted) {
      setState(() => _cargando = true);
    }

    final hayRed = await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed) {
      final pendientesCola = await _obtenerHistoriasPendientesColaLocal();
      if (!mounted) return;
      setState(() {
        _modoOfflineActivo = true;
        if (pendientesCola.isNotEmpty) {
          final remotasActuales = _historiasCompletadas
              .where((h) => h is Map && h['_pendiente_sync'] != true)
              .toList();
          _historiasCompletadas = [...pendientesCola, ...remotasActuales];
        }
        _cargando = false;
      });
      return;
    }

    if (!kIsWeb && OfflineSyncService.instance.tienePendientes) {
      await OfflineSyncService.instance.sincronizarTodoPendiente();
    }

    final results = await Future.wait([
      ApiService.obtenerHistoriasMedico(medicoId: _medicoId),
      ApiService.obtenerPacientesMedico(medicoId: _medicoId),
      ApiService.obtenerServiciosMedico(_medicoId)
    ]);

    if (!mounted) return;

    final resArchivo = results[0];
    final resPac = results[1];
    final resCat = results[2];

    final List historiasTemp = [];
    final List examenesSueltosTemp = [];
    bool respuestaArchivoValida = false;

    if (resArchivo is Map && resArchivo['status'] == 'success') {
      respuestaArchivoValida = true;
      final raw = resArchivo['consultas_completadas'] ?? resArchivo['data'] ?? resArchivo['historias'] ?? [];
      if (raw is List) {
        for (final item in raw) {
          if (item is! Map) continue;
          final mapItem = Map<String, dynamic>.from(item);
          if (_esConsultaCompletada(mapItem)) {
            historiasTemp.add(mapItem);
          }
        }
      }

      final rawSueltos = resArchivo['examenes_independientes'] ??
          resArchivo['examenes_sueltos'] ??
          resArchivo['examenes_sin_historia'] ??
          [];
      if (rawSueltos is List) {
        for (final ex in rawSueltos) {
          if (ex is Map) {
            examenesSueltosTemp.add(Map<String, dynamic>.from(ex));
          }
        }
      }
    }

    if (resPac is Map && resPac['status'] == 'success' && resPac['data'] is List) {
      _pacientes = List.from(resPac['data']);
    }

    if (resCat is Map && resCat['status'] == 'success') {
      final data = resCat['data'] is Map ? resCat['data'] : resCat;
      final tasa = data['tasa_bcv'] ?? data['tasa_usd'] ?? data['ultima_tasa'];
      if (tasa != null) {
        final rawTasa = tasa is Map ? (tasa['tasa_usd'] ?? tasa['valor'] ?? '1') : tasa.toString();
        final parsed = double.tryParse(rawTasa.toString());
        if (parsed != null && parsed > 0) _tasaBcv = parsed;
      }
    }

    final pendientesAunEnCola = await _obtenerHistoriasPendientesColaLocal();

    if (respuestaArchivoValida) {
      _historiasCompletadas = [...pendientesAunEnCola, ...historiasTemp];
      _examenesIndependientes = examenesSueltosTemp;
      await _guardarCacheArchivoLocal();
    } else if (pendientesAunEnCola.isNotEmpty) {
      final remotasPrevias = _historiasCompletadas
          .where((h) => h is Map && h['_pendiente_sync'] != true)
          .toList();
      _historiasCompletadas = [...pendientesAunEnCola, ...remotasPrevias];
    }

    if (!mounted) return;
    setState(() {
      _modoOfflineActivo = !respuestaArchivoValida && !ConnectivityService.instance.isOnline;
      _cargando = false;
      _paginaActual = 1;
    });
  }

  bool _cumpleFiltroFecha(String rawFecha) {
    if (_fechaDesde == null && _fechaHasta == null) return true;
    final dt = _parsearFechaRegistro(rawFecha);
    if (dt == null) return false;
    if (_fechaDesde != null) {
      final desde = DateTime(_fechaDesde!.year, _fechaDesde!.month, _fechaDesde!.day);
      if (dt.isBefore(desde)) return false;
    }
    if (_fechaHasta != null) {
      final hasta = DateTime(_fechaHasta!.year, _fechaHasta!.month, _fechaHasta!.day);
      if (dt.isAfter(hasta)) return false;
    }
    return true;
  }

  List get _registrosFiltradosYOrdenados {
    final q = _buscadorCtrl.text.trim().toLowerCase();
    final List salida = [];

    if (_filtroTipoArchivo == 'todos' || _filtroTipoArchivo == 'consultas') {
      for (final h in _historiasCompletadas) {
        final medIdReg = int.tryParse((h['medico_id'] ?? _medicoId).toString()) ?? _medicoId;
        if (medIdReg > 0 && _medicoId > 0 && medIdReg != _medicoId) continue;

        final pacId = int.tryParse((h['paciente_id'] ?? '0').toString()) ?? 0;
        if (_filtroPacienteId > 0 && pacId != _filtroPacienteId) continue;

        final fechaRaw = (h['fecha_registro'] ?? '').toString();
        if (!_cumpleFiltroFecha(fechaRaw)) continue;

        final nombre = '${h['paciente_nombre'] ?? h['nombre'] ?? ''} ${h['paciente_apellido'] ?? h['apellido'] ?? ''}'
            .trim();
        final nombreLower = nombre.toLowerCase();
        final cedula = (h['cedula'] ?? h['paciente_cedula'] ?? '').toString().toLowerCase();
        final diag = (h['diagnostico'] ?? '').toString().toLowerCase();

        final rawExs = h['examenes'] ?? h['examenes_asociados'] ?? [];
        final List exs = rawExs is List ? rawExs : [];

        if (q.isNotEmpty) {
          final matchExamen = exs.any((e) {
            if (e is! Map) return false;
            final t = (e['tipo_examen'] ?? e['tipo'] ?? '').toString().toLowerCase();
            return t.contains(q);
          });
          if (!nombreLower.contains(q) && !cedula.contains(q) && !diag.contains(q) && !matchExamen) {
            continue;
          }
        }

        if (_filtroEstatus == 'pendiente') {
          final tienePendiente = exs.any((e) {
            if (e is! Map) return false;
            final st = (e['estado_examen'] ?? e['estatus'] ?? '').toString().toLowerCase();
            return !st.contains('completad') && !st.contains('realizad');
          });
          if (!tienePendiente) continue;
        }

        salida.add({
          ...h,
          '_tipo_tarjeta': 'consulta',
          '_sort_nombre': nombreLower,
          '_sort_fecha': _parsearFechaRegistro(fechaRaw)?.millisecondsSinceEpoch ?? 0,
        });
      }
    }

    if (_filtroTipoArchivo == 'todos' || _filtroTipoArchivo == 'examenes') {
      for (final ex in _examenesIndependientes) {
        final medIdReg = int.tryParse((ex['medico_id'] ?? _medicoId).toString()) ?? _medicoId;
        if (medIdReg > 0 && _medicoId > 0 && medIdReg != _medicoId) continue;

        final pacId = int.tryParse((ex['paciente_id'] ?? '0').toString()) ?? 0;
        if (_filtroPacienteId > 0 && pacId != _filtroPacienteId) continue;

        final fechaRaw = (ex['fecha_examen'] ?? ex['fecha_registro'] ?? '').toString();
        if (!_cumpleFiltroFecha(fechaRaw)) continue;

        final nombre = '${ex['paciente_nombre'] ?? ex['nombre'] ?? ''} ${ex['paciente_apellido'] ?? ex['apellido'] ?? ''}'
            .trim();
        final nombreLower = nombre.toLowerCase();
        final cedula = (ex['cedula'] ?? ex['paciente_cedula'] ?? '').toString().toLowerCase();
        final tipoEx = (ex['tipo_examen'] ?? ex['tipo'] ?? '').toString().toLowerCase();

        if (q.isNotEmpty && !nombreLower.contains(q) && !cedula.contains(q) && !tipoEx.contains(q)) {
          continue;
        }

        final estRaw = (ex['estado_examen'] ?? ex['estatus'] ?? '').toString().toLowerCase();
        final esCompletado = estRaw.contains('completad') || estRaw.contains('realizad');
        if (_filtroEstatus == 'completado' && !esCompletado) continue;
        if (_filtroEstatus == 'pendiente' && esCompletado) continue;

        salida.add({
          ...ex,
          '_tipo_tarjeta': 'examen_solo',
          '_sort_nombre': nombreLower,
          '_sort_fecha': _parsearFechaRegistro(fechaRaw)?.millisecondsSinceEpoch ?? 0,
        });
      }

      if (_filtroTipoArchivo == 'examenes') {
        for (final h in _historiasCompletadas) {
          final medIdReg = int.tryParse((h['medico_id'] ?? _medicoId).toString()) ?? _medicoId;
          if (medIdReg > 0 && _medicoId > 0 && medIdReg != _medicoId) continue;

          final pacId = int.tryParse((h['paciente_id'] ?? '0').toString()) ?? 0;
          if (_filtroPacienteId > 0 && pacId != _filtroPacienteId) continue;

          final rawExs = h['examenes'] ?? h['examenes_asociados'] ?? [];
          if (rawExs is! List || rawExs.isEmpty) continue;

          final nombre = '${h['paciente_nombre'] ?? h['nombre'] ?? ''} ${h['paciente_apellido'] ?? h['apellido'] ?? ''}'
              .trim();
          final nombreLower = nombre.toLowerCase();
          final cedula = (h['cedula'] ?? h['paciente_cedula'] ?? '').toString().toLowerCase();
          final whatsapp = (h['whatsapp'] ?? h['paciente_whatsapp'] ?? 'N/D').toString();

          for (final exRaw in rawExs) {
            if (exRaw is! Map) continue;
            final fechaRaw = (exRaw['fecha_examen'] ?? h['fecha_registro'] ?? '').toString();
            if (!_cumpleFiltroFecha(fechaRaw)) continue;

            final tipoEx = (exRaw['tipo_examen'] ?? exRaw['tipo'] ?? '').toString().toLowerCase();
            if (q.isNotEmpty && !nombreLower.contains(q) && !cedula.contains(q) && !tipoEx.contains(q)) {
              continue;
            }

            final estRaw = (exRaw['estado_examen'] ?? exRaw['estatus'] ?? '').toString().toLowerCase();
            final esCompletado = estRaw.contains('completad') || estRaw.contains('realizad');
            if (_filtroEstatus == 'completado' && !esCompletado) continue;
            if (_filtroEstatus == 'pendiente' && esCompletado) continue;

            salida.add({
              ...exRaw,
              'paciente_id': pacId,
              'paciente_nombre': h['paciente_nombre'] ?? h['nombre'] ?? '',
              'paciente_apellido': h['paciente_apellido'] ?? h['apellido'] ?? '',
              'cedula': h['cedula'] ?? h['paciente_cedula'] ?? 'N/D',
              'whatsapp': whatsapp,
              'fecha_examen': fechaRaw,
              '_consulta_origen_id': h['id'],
              '_tipo_tarjeta': 'examen_solo',
              '_sort_nombre': nombreLower,
              '_sort_fecha': _parsearFechaRegistro(fechaRaw)?.millisecondsSinceEpoch ?? 0,
            });
          }
        }
      }
    }

    salida.sort((a, b) {
      if (_ordenamiento == 'fecha_asc') {
        return (a['_sort_fecha'] as int).compareTo(b['_sort_fecha'] as int);
      } else if (_ordenamiento == 'paciente_asc') {
        return (a['_sort_nombre'] as String).compareTo(b['_sort_nombre'] as String);
      } else if (_ordenamiento == 'paciente_desc') {
        return (b['_sort_nombre'] as String).compareTo(a['_sort_nombre'] as String);
      }
      return (b['_sort_fecha'] as int).compareTo(a['_sort_fecha'] as int);
    });

    return salida;
  }

  dynamic _seleccionarFechaFiltro({required bool esDesde}) async {
    final inicial = esDesde
        ? (_fechaDesde ?? DateTime.now())
        : (_fechaHasta ?? _fechaDesde ?? DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: inicial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() {
        if (esDesde) {
          _fechaDesde = picked;
        } else {
          _fechaHasta = picked;
        }
        _paginaActual = 1;
      });
    }
  }

  void _limpiarFiltrosSecundarios() {
    setState(() {
      _buscadorCtrl.clear();
      _filtroPacienteId = 0;
      _filtroEstatus = 'todos';
      _fechaDesde = null;
      _fechaHasta = null;
      _ordenamiento = 'fecha_desc';
      _paginaActual = 1;
    });
  }

  void _abrirDialogoComenzarConsulta() {
    final tema = AppThemeController.instance;
    int? pacienteIdSel = _filtroPacienteId > 0
        ? _filtroPacienteId
        : (_pacientes.isNotEmpty
            ? int.tryParse((_pacientes.first['user_id'] ?? _pacientes.first['id'] ?? '').toString())
            : null);
    final citaIdCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setStateDialog) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              title: Row(
                children: [
                  Icon(Icons.medical_information_outlined, color: tema.primary),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Iniciar Nueva Consulta Médica',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 440,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Seleccionar Paciente: *',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                    const SizedBox(height: 6),
                    if (_pacientes.isEmpty)
                      const Text(
                        'No tienes pacientes asociados aún.',
                        style: TextStyle(color: Colors.red, fontSize: 13),
                      )
                    else
                      DropdownButtonFormField<int>(
                        initialValue: pacienteIdSel,
                        isExpanded: true,
                        decoration: InputDecoration(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        items: _pacientes.map<DropdownMenuItem<int>>((p) {
                          final id = int.tryParse((p['user_id'] ?? p['id'] ?? '0').toString()) ?? 0;
                          final nom = '${p['nombre'] ?? ''} ${p['apellido'] ?? ''}'.trim();
                          final ced = (p['cedula'] ?? '').toString();
                          return DropdownMenuItem<int>(
                            value: id,
                            child: Text(
                              ced.isNotEmpty ? '$nom - C.I: $ced' : nom,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: (val) => setStateDialog(() => pacienteIdSel = val),
                      ),
                    const SizedBox(height: 16),
                    const Text(
                      'ID de Cita (Opcional):',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: citaIdCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        hintText: 'Ej. 102',
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tema.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: pacienteIdSel == null
                      ? null
                      : () {
                          final elegido = _pacientes.firstWhere(
                            (p) => (int.tryParse((p['user_id'] ?? p['id'] ?? '0').toString()) ?? 0) == pacienteIdSel,
                            orElse: () => {},
                          );
                          final cId = int.tryParse(citaIdCtrl.text.trim()) ?? 0;
                          Navigator.pop(ctx);
                          setState(() {
                            _pacienteEnConsulta = Map<String, dynamic>.from(elegido as Map);
                            _citaIdEnConsulta = cId;
                            _montoEnConsulta = 0.0;
                          });
                        },
                  child: const Text('Iniciar Consulta', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _abrirDialogoAgregarExamen({
    Map? pacientePreseleccionado,
    int? historiaPreseleccionadaId,
    Map? examenEditar,
  }) {
    Map? pacPre = pacientePreseleccionado;
    if (pacPre == null && _filtroPacienteId > 0) {
      final encontrado = _pacientes.where(
        (p) => (int.tryParse((p['user_id'] ?? p['id'] ?? '0').toString()) ?? 0) == _filtroPacienteId,
      );
      if (encontrado.isNotEmpty) {
        pacPre = Map.from(encontrado.first as Map);
      }
    }

    ExamenEstudioFormDialog.mostrar(
      context,
      medicoId: _medicoId,
      pacientes: _pacientes,
      historiasCompletadas: _historiasCompletadas,
      pacientePreseleccionado: pacPre,
      historiaPreseleccionadaId: historiaPreseleccionadaId,
      examenEditar: examenEditar,
      onGuardadoExitoso: _cargarDatos,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final esMovil = MediaQuery.of(context).size.width < 768;

    if (_pacienteEnConsulta != null) {
      final pacienteConMonto = Map<String, dynamic>.from(_pacienteEnConsulta!);
      if (_montoEnConsulta > 0) {
        pacienteConMonto['monto_consulta'] = _montoEnConsulta;
        pacienteConMonto['total_usd'] = _montoEnConsulta;
      }

      return HistoriaClinicaForm(
        medicoId: _medicoId,
        paciente: pacienteConMonto,
        citaId: _citaIdEnConsulta,
        tasaBcv: _tasaBcv,
        onVolver: () {
          setState(() {
            _pacienteEnConsulta = null;
            _citaIdEnConsulta = 0;
            _montoEnConsulta = 0.0;
          });
        },
        onGuardadoExitoso: () async {
          setState(() {
            _pacienteEnConsulta = null;
            _citaIdEnConsulta = 0;
            _montoEnConsulta = 0.0;
          });
          await _cargarDatos();
          widget.onConsultaGuardada?.call();
        },
      );
    }

    final todosFiltrados = _registrosFiltradosYOrdenados;
    final totalRegistros = todosFiltrados.length;
    final totalPaginas = totalRegistros == 0 ? 1 : (totalRegistros / _itemsPorPagina).ceil();
    final paginaSegura = _paginaActual.clamp(1, totalPaginas);
    final inicioIdx = (paginaSegura - 1) * _itemsPorPagina;
    final finIdx = (inicioIdx + _itemsPorPagina) > totalRegistros
        ? totalRegistros
        : (inicioIdx + _itemsPorPagina);
    final visiblesPagina = totalRegistros == 0
        ? []
        : todosFiltrados.sublist(inicioIdx, finIdx);

    return Container(
      padding: EdgeInsets.all(esMovil ? 16 : 22),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.borderSoft),
        boxShadow: [
          BoxShadow(color: tema.primaryDark.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_modoOfflineActivo || OfflineSyncService.instance.tienePendientes)
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: _modoOfflineActivo ? Colors.orange.shade50 : Colors.blue.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: _modoOfflineActivo ? Colors.orange.shade300 : Colors.blue.shade200,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    _modoOfflineActivo ? Icons.cloud_off_outlined : Icons.sync_outlined,
                    size: 19,
                    color: _modoOfflineActivo ? Colors.orange.shade800 : Colors.blue.shade800,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _modoOfflineActivo
                          ? 'Modo sin conexión • Mostrando archivo clínico guardado localmente en SQLite.'
                          : 'Hay ${OfflineSyncService.instance.pendientesCount} registro(s) pendientes por sincronizar con el servidor.',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: _modoOfflineActivo ? Colors.orange.shade900 : Colors.blue.shade900,
                      ),
                    ),
                  ),
                  if (!_modoOfflineActivo && OfflineSyncService.instance.tienePendientes)
                    TextButton(
                      onPressed: () async {
                        await OfflineSyncService.instance.sincronizarTodoPendiente(
                          incluirErroresPrevios: true,
                        );
                        await _cargarDatos();
                      },
                      child: const Text('Sincronizar ahora'),
                    ),
                ],
              ),
            ),

          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 14,
            runSpacing: 14,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(Icons.folder_open_outlined, color: tema.primary, size: 24),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          'Archivo Clínico: Consultas Completadas y Exámenes',
                          style: TextStyle(
                            fontSize: esMovil ? 17 : 19,
                            fontWeight: FontWeight.bold,
                            color: tema.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Visualiza las consultas completadas con sus exámenes asociados, informes médicos en PDF y estudios independientes.',
                    style: TextStyle(fontSize: 13, color: tema.textSecondary),
                  ),
                ],
              ),
              if (esMovil)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: tema.primary,
                        side: BorderSide(color: tema.primary, width: 1.4),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () => _abrirDialogoAgregarExamen(),
                      icon: const Icon(Icons.biotech_outlined, size: 19),
                      label: const Text('Agregar Exámenes', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(height: 10),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: tema.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: _abrirDialogoComenzarConsulta,
                      icon: const Icon(Icons.add_circle_outline, size: 19),
                      label: const Text('Comenzar Consulta', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                )
              else
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: tema.primary,
                        side: BorderSide(color: tema.primary, width: 1.4),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () => _abrirDialogoAgregarExamen(),
                      icon: const Icon(Icons.biotech_outlined, size: 19),
                      label: const Text('Agregar Exámenes', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: tema.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: _abrirDialogoComenzarConsulta,
                      icon: const Icon(Icons.add_circle_outline, size: 19),
                      label: const Text('Comenzar Consulta', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 18),

          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ChoiceChip(
                label: const Text('Todos', style: TextStyle(fontWeight: FontWeight.w600)),
                selected: _filtroTipoArchivo == 'todos',
                selectedColor: tema.primary.withValues(alpha: 0.2),
                onSelected: (_) => setState(() {
                  _filtroTipoArchivo = 'todos';
                  _paginaActual = 1;
                }),
              ),
              ChoiceChip(
                label: const Text('Consultas', style: TextStyle(fontWeight: FontWeight.w600)),
                selected: _filtroTipoArchivo == 'consultas',
                selectedColor: tema.primary.withValues(alpha: 0.2),
                onSelected: (_) => setState(() {
                  _filtroTipoArchivo = 'consultas';
                  _paginaActual = 1;
                }),
              ),
              ChoiceChip(
                label: const Text('Exámenes', style: TextStyle(fontWeight: FontWeight.w600)),
                selected: _filtroTipoArchivo == 'examenes',
                selectedColor: tema.primary.withValues(alpha: 0.2),
                onSelected: (_) => setState(() {
                  _filtroTipoArchivo = 'examenes';
                  _paginaActual = 1;
                }),
              ),
              if (!esMovil) const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _cargarDatos,
                icon: const Icon(Icons.refresh, size: 17),
                label: const Text('Actualizar'),
              ),
            ],
          ),
          const SizedBox(height: 14),

          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: tema.background,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: tema.borderSoft),
            ),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: esMovil ? double.infinity : 240,
                  child: TextField(
                    controller: _buscadorCtrl,
                    onChanged: (_) => setState(() => _paginaActual = 1),
                    decoration: InputDecoration(
                      hintText: 'Buscar paciente, C.I., diagnóstico...',
                      prefixIcon: const Icon(Icons.search, size: 18),
                      isDense: true,
                      filled: true,
                      fillColor: tema.surface,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),

                SizedBox(
                  width: esMovil ? double.infinity : 210,
                  child: DropdownButtonFormField<int>(
                    initialValue: _filtroPacienteId,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Paciente',
                      isDense: true,
                      filled: true,
                      fillColor: tema.surface,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    items: [
                      const DropdownMenuItem<int>(
                        value: 0,
                        child: Text('Todos los pacientes', overflow: TextOverflow.ellipsis),
                      ),
                      ..._pacientes.map<DropdownMenuItem<int>>((p) {
                        final id = int.tryParse((p['user_id'] ?? p['id'] ?? '0').toString()) ?? 0;
                        final nom = '${p['nombre'] ?? ''} ${p['apellido'] ?? ''}'.trim();
                        return DropdownMenuItem<int>(
                          value: id,
                          child: Text(nom.isEmpty ? 'Paciente #$id' : nom, overflow: TextOverflow.ellipsis),
                        );
                      }),
                    ],
                    onChanged: (val) => setState(() {
                      _filtroPacienteId = val ?? 0;
                      _paginaActual = 1;
                    }),
                  ),
                ),

                SizedBox(
                  width: esMovil ? double.infinity : 185,
                  child: DropdownButtonFormField<String>(
                    initialValue: _filtroEstatus,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Estatus',
                      isDense: true,
                      filled: true,
                      fillColor: tema.surface,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    items: const [
                      DropdownMenuItem<String>(value: 'todos', child: Text('Todos los estatus')),
                      DropdownMenuItem<String>(value: 'completado', child: Text('Completada / Realizado')),
                      DropdownMenuItem<String>(value: 'pendiente', child: Text('Pendiente')),
                    ],
                    onChanged: (val) => setState(() {
                      _filtroEstatus = val ?? 'todos';
                      _paginaActual = 1;
                    }),
                  ),
                ),

                if (esMovil)
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: tema.surface,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          onPressed: () => _seleccionarFechaFiltro(esDesde: true),
                          icon: const Icon(Icons.calendar_today_outlined, size: 16),
                          label: Text(
                            _fechaDesde == null ? 'Desde: Todas' : 'Desde: ${_formatearFechaCorta(_fechaDesde!)}',
                            style: const TextStyle(fontSize: 12),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: tema.surface,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          onPressed: () => _seleccionarFechaFiltro(esDesde: false),
                          icon: const Icon(Icons.event_outlined, size: 16),
                          label: Text(
                            _fechaHasta == null ? 'Hasta: Todas' : 'Hasta: ${_formatearFechaCorta(_fechaHasta!)}',
                            style: const TextStyle(fontSize: 12),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  )
                else ...[
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: tema.surface,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () => _seleccionarFechaFiltro(esDesde: true),
                    icon: const Icon(Icons.calendar_today_outlined, size: 16),
                    label: Text(
                      _fechaDesde == null ? 'Desde: Todas' : 'Desde: ${_formatearFechaCorta(_fechaDesde!)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: tema.surface,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () => _seleccionarFechaFiltro(esDesde: false),
                    icon: const Icon(Icons.event_outlined, size: 16),
                    label: Text(
                      _fechaHasta == null ? 'Hasta: Todas' : 'Hasta: ${_formatearFechaCorta(_fechaHasta!)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],

                SizedBox(
                  width: esMovil ? double.infinity : 195,
                  child: DropdownButtonFormField<String>(
                    initialValue: _ordenamiento,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Ordenar por',
                      isDense: true,
                      filled: true,
                      fillColor: tema.surface,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    items: const [
                      DropdownMenuItem<String>(value: 'fecha_desc', child: Text('Fecha (Más recientes)')),
                      DropdownMenuItem<String>(value: 'fecha_asc', child: Text('Fecha (Más antiguos)')),
                      DropdownMenuItem<String>(value: 'paciente_asc', child: Text('Paciente (A - Z)')),
                      DropdownMenuItem<String>(value: 'paciente_desc', child: Text('Paciente (Z - A)')),
                    ],
                    onChanged: (val) => setState(() {
                      _ordenamiento = val ?? 'fecha_desc';
                      _paginaActual = 1;
                    }),
                  ),
                ),

                if (_buscadorCtrl.text.isNotEmpty ||
                    _filtroPacienteId != 0 ||
                    _filtroEstatus != 'todos' ||
                    _fechaDesde != null ||
                    _fechaHasta != null ||
                    _ordenamiento != 'fecha_desc')
                  SizedBox(
                    width: esMovil ? double.infinity : null,
                    child: TextButton.icon(
                      onPressed: _limpiarFiltrosSecundarios,
                      icon: const Icon(Icons.filter_alt_off_outlined, size: 17),
                      label: const Text('Limpiar filtros'),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          if (_cargando)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(40),
                child: CircularProgressIndicator(color: tema.primary),
              ),
            )
          else if (visiblesPagina.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 20),
              decoration: BoxDecoration(
                color: tema.background,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: tema.borderSoft),
              ),
              child: Column(
                children: [
                  Icon(Icons.folder_off_outlined, size: 38, color: tema.textSecondary),
                  const SizedBox(height: 10),
                  Text(
                    'No se encontraron registros con los filtros seleccionados.',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: tema.textPrimary),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Prueba ajustando los filtros o registra una nueva consulta o examen.',
                    style: TextStyle(fontSize: 13, color: tema.textSecondary),
                  ),
                ],
              ),
            )
          else
            Column(
              children: visiblesPagina.map((item) {
                final mapItem = Map<String, dynamic>.from(item as Map);
                if (mapItem['_tipo_tarjeta'] == 'examen_solo') {
                  return _construirTarjetaExamenIndependiente(tema, mapItem);
                }
                return _construirTarjetaHistoria(tema, mapItem);
              }).toList(),
            ),

          if (!_cargando && totalRegistros > 0) ...[
            const SizedBox(height: 10),
            Container(
              padding: EdgeInsets.symmetric(horizontal: esMovil ? 12 : 16, vertical: 12),
              decoration: BoxDecoration(
                color: tema.background,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: tema.borderSoft),
              ),
              child: esMovil
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Text(
                              'Mostrando ${inicioIdx + 1} - $finIdx de $totalRegistros registros',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: tema.textSecondary,
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('Por página:', style: TextStyle(fontSize: 12, color: tema.textSecondary)),
                                const SizedBox(width: 6),
                                DropdownButton<int>(
                                  value: _itemsPorPagina,
                                  isDense: true,
                                  underline: const SizedBox(),
                                  items: const [
                                    DropdownMenuItem<int>(value: 5, child: Text('5')),
                                    DropdownMenuItem<int>(value: 10, child: Text('10')),
                                    DropdownMenuItem<int>(value: 20, child: Text('20')),
                                    DropdownMenuItem<int>(value: 50, child: Text('50')),
                                  ],
                                  onChanged: (val) {
                                    if (val != null) {
                                      setState(() {
                                        _itemsPorPagina = val;
                                        _paginaActual = 1;
                                      });
                                    }
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                                ),
                                onPressed: paginaSegura > 1
                                    ? () => setState(() => _paginaActual = paginaSegura - 1)
                                    : null,
                                icon: const Icon(Icons.chevron_left, size: 17),
                                label: const Text('Anterior', style: TextStyle(fontSize: 12.5)),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              child: Text(
                                '$paginaSegura / $totalPaginas',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                  color: tema.textPrimary,
                                ),
                              ),
                            ),
                            Expanded(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                                ),
                                onPressed: paginaSegura < totalPaginas
                                    ? () => setState(() => _paginaActual = paginaSegura + 1)
                                    : null,
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text('Siguiente', style: TextStyle(fontSize: 12.5)),
                                    SizedBox(width: 4),
                                    Icon(Icons.chevron_right, size: 17),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    )
                  : Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 10,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Mostrando ${inicioIdx + 1} - $finIdx de $totalRegistros registros',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tema.textSecondary),
                            ),
                            const SizedBox(width: 16),
                            Text('Por página:', style: TextStyle(fontSize: 12, color: tema.textSecondary)),
                            const SizedBox(width: 6),
                            DropdownButton<int>(
                              value: _itemsPorPagina,
                              underline: const SizedBox(),
                              items: const [
                                DropdownMenuItem<int>(value: 5, child: Text('5')),
                                DropdownMenuItem<int>(value: 10, child: Text('10')),
                                DropdownMenuItem<int>(value: 20, child: Text('20')),
                                DropdownMenuItem<int>(value: 50, child: Text('50')),
                              ],
                              onChanged: (val) {
                                if (val != null) {
                                  setState(() {
                                    _itemsPorPagina = val;
                                    _paginaActual = 1;
                                  });
                                }
                              },
                            ),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            OutlinedButton.icon(
                              onPressed: paginaSegura > 1
                                  ? () => setState(() => _paginaActual = paginaSegura - 1)
                                  : null,
                              icon: const Icon(Icons.chevron_left, size: 18),
                              label: const Text('Anterior'),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              child: Text(
                                'Página $paginaSegura de $totalPaginas',
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: tema.textPrimary),
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: paginaSegura < totalPaginas
                                  ? () => setState(() => _paginaActual = paginaSegura + 1)
                                  : null,
                              icon: const Icon(Icons.chevron_right, size: 18),
                              label: const Text('Siguiente'),
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _construirTarjetaExamenIndependiente(AppThemeController tema, Map<String, dynamic> ex) {
    final pacId = int.tryParse((ex['paciente_id'] ?? '0').toString()) ?? 0;
    final exId = (ex['id'] ?? '').toString();
    final nombrePac = '${ex['paciente_nombre'] ?? ex['nombre'] ?? ''} ${ex['paciente_apellido'] ?? ex['apellido'] ?? ''}'.trim();
    final cedula = (ex['cedula'] ?? ex['paciente_cedula'] ?? 'N/D').toString();
    final whatsapp = (ex['whatsapp'] ?? ex['paciente_whatsapp'] ?? 'N/D').toString();
    final fechaReg = (ex['fecha_examen'] ?? ex['fecha_registro'] ?? '').toString();
    final tipo = (ex['tipo_examen'] ?? ex['tipo'] ?? 'Estudio Clínico').toString();
    final desc = (ex['descripcion_solicitud'] ?? ex['resultado'] ?? 'Sin descripción').toString();
    final obs = (ex['observaciones_medico'] ?? ex['observaciones'] ?? '').toString();
    final responsable = (ex['responsable_carga'] ?? 'medico').toString().toLowerCase().trim();
    final esCargaPaciente = responsable == 'paciente';
    final estRaw = (ex['estado_examen'] ?? ex['estatus'] ?? '').toString().toLowerCase();
    final completado = estRaw.contains('completad') || estRaw.contains('realizad');
    final urlsArchivos = _extraerUrlsArchivosExamen(ex);
    final consultaOrigenId = ex['_consulta_origen_id'];

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.primary.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 4,
                    children: [
                      Text(
                        nombrePac.isEmpty ? 'Paciente #${ex['paciente_id'] ?? ''}' : nombrePac,
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: tema.primary),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.blue.shade200),
                        ),
                        child: Text(
                          consultaOrigenId != null
                              ? 'ESTUDIO DE CONSULTA #$consultaOrigenId'
                              : 'ESTUDIO SIN CONSULTA ASOCIADA',
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.blue.shade800),
                        ),
                      ),
                      if (esCargaPaciente)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.purple.shade50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.purple.shade200),
                          ),
                          child: Text(
                            'SUBIDA POR PACIENTE',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.purple.shade800),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Cédula: $cedula  |  WhatsApp: $whatsapp',
                    style: TextStyle(fontSize: 12, color: tema.textSecondary),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: tema.background,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: tema.borderSoft),
                    ),
                    child: Text(
                      'Fecha: $fechaReg',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: tema.textSecondary),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: 'Editar examen / actualizar resultados',
                    child: IconButton(
                      onPressed: () => _abrirDialogoAgregarExamen(examenEditar: ex),
                      icon: Icon(Icons.edit_outlined, color: tema.primary, size: 20),
                      style: IconButton.styleFrom(
                        backgroundColor: tema.primary.withValues(alpha: 0.1),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Tooltip(
                    message: 'Eliminar examen',
                    child: IconButton(
                      onPressed: () => _confirmarYEliminarExamen(ex),
                      icon: Icon(Icons.delete_outline, color: Colors.red.shade700, size: 20),
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.red.shade50,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const Divider(height: 22),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: tema.background,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tema.borderSoft),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 6,
                  children: [
                    Text(
                      'Estudio: $tipo',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: tema.textPrimary),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: completado ? Colors.green.shade100 : Colors.amber.shade100,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        completado ? 'REALIZADO / COMPLETADO' : 'PENDIENTE POR PROCESAR',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: completado ? Colors.green.shade900 : Colors.amber.shade900,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text('Descripción: $desc', style: TextStyle(fontSize: 13, color: tema.textSecondary)),
                if (obs.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text('Observaciones del médico: $obs', style: TextStyle(fontSize: 13, color: tema.textSecondary)),
                ],
                if (urlsArchivos.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: tema.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: () => _abrirArchivosExamen(
                        'Estudio: $tipo',
                        urlsArchivos,
                        pacienteId: pacId,
                        referenciaId: exId,
                      ),
                      icon: Icon(
                        urlsArchivos.length == 1
                            ? Icons.visibility_outlined
                            : Icons.folder_copy_outlined,
                        size: 17,
                      ),
                      label: Text(
                        urlsArchivos.length == 1
                            ? 'Ver / Descargar Resultado'
                            : 'Ver Archivos (${urlsArchivos.length})',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ] else if (esCargaPaciente) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      'En espera de que el paciente adjunte los resultados.',
                      style: TextStyle(
                        fontSize: 12,
                        fontStyle: FontStyle.italic,
                        color: Colors.purple.shade800,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirTarjetaHistoria(AppThemeController tema, Map<String, dynamic> h) {
    final pacId = int.tryParse((h['paciente_id'] ?? '0').toString()) ?? 0;
    final historiaId = (h['id'] ?? '').toString();
    final esPendienteSync = h['_pendiente_sync'] == true;
    final esErrorSync = h['_estatus_cola'] == 'error';
    final nombrePac = '${h['paciente_nombre'] ?? h['nombre'] ?? ''} ${h['paciente_apellido'] ?? h['apellido'] ?? ''}'.trim();
    final cedula = (h['cedula'] ?? h['paciente_cedula'] ?? 'N/D').toString();
    final whatsapp = (h['whatsapp'] ?? h['paciente_whatsapp'] ?? 'N/D').toString();
    final fechaReg = (h['fecha_registro'] ?? '').toString();
    final motivo = (h['motivo_consulta'] ?? 'No especificado').toString();
    final diagnostico = (h['diagnostico'] ?? '').toString();
    final tratamiento = (h['tratamiento'] ?? '').toString();
    final planTrabajo = (h['plan_medico'] ?? h['plan_trabajo'] ?? '').toString();
    final urlPdf = _resolverUrlCompleta(
      (h['url_informe_pdf'] ?? h['url_pdf_informe'] ?? h['pdf_url'] ?? h['pdf_path'] ?? '').toString(),
    );

    final rawExamenes = h['examenes'] ?? h['examenes_asociados'] ?? [];
    final List examenes = rawExamenes is List ? rawExamenes : [];

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: esPendienteSync ? Colors.orange.shade300 : tema.borderSoft,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 4,
                    children: [
                      Text(
                        nombrePac.isEmpty ? 'Paciente #${h['paciente_id'] ?? ''}' : nombrePac,
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: tema.primary),
                      ),
                      if (esPendienteSync)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: esErrorSync ? Colors.red.shade100 : Colors.orange.shade100,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            esErrorSync
                                ? '⚠ ERROR AL SINCRONIZAR'
                                : '⏳ PENDIENTE DE SINCRONIZAR',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: esErrorSync ? Colors.red.shade900 : Colors.orange.shade900,
                            ),
                          ),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.green.shade100,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '✔ COMPLETADA',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.green.shade900),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Cédula: $cedula  |  WhatsApp: $whatsapp',
                    style: TextStyle(fontSize: 12, color: tema.textSecondary),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: tema.background,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: tema.borderSoft),
                ),
                child: Text(
                  'Fecha: $fechaReg',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: tema.textSecondary),
                ),
              ),
            ],
          ),
          const Divider(height: 22),

          LayoutBuilder(
            builder: (context, constraints) {
              final dosCols = constraints.maxWidth >= 650;
              final col1 = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Motivo de Consulta:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: tema.textPrimary)),
                  const SizedBox(height: 2),
                  Text(motivo, style: TextStyle(fontSize: 13, color: tema.textSecondary)),
                  const SizedBox(height: 10),
                  Text('Diagnóstico Definitivo:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: tema.textPrimary)),
                  const SizedBox(height: 2),
                  Text(diagnostico, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tema.textPrimary)),
                ],
              );
              final col2 = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Tratamiento y Récipes Médicos:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: tema.textPrimary)),
                  const SizedBox(height: 2),
                  Text(tratamiento, style: TextStyle(fontSize: 13, color: tema.textSecondary)),
                  if (planTrabajo.trim().isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text('Plan de Trabajo:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: tema.textPrimary)),
                    const SizedBox(height: 2),
                    Text(planTrabajo, style: TextStyle(fontSize: 13, color: tema.textSecondary)),
                  ],
                ],
              );

              if (dosCols) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: col1),
                    const SizedBox(width: 24),
                    Expanded(child: col2),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [col1, const SizedBox(height: 12), col2],
              );
            },
          ),
          const SizedBox(height: 16),

          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: tema.background,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tema.borderSoft),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'EXÁMENES Y ESTUDIOS ASOCIADOS (${examenes.length})',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: tema.textPrimary),
                ),
                const SizedBox(height: 8),
                if (examenes.isEmpty)
                  Text(
                    'No se registraron exámenes complementarios en esta consulta.',
                    style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: tema.textSecondary),
                  )
                else
                  Column(
                    children: examenes.map((exRaw) {
                      final ex = exRaw is Map ? Map<String, dynamic>.from(exRaw) : <String, dynamic>{};
                      final exId = (ex['id'] ?? '').toString();
                      final tipo = (ex['tipo_examen'] ?? ex['tipo'] ?? 'Estudio Clínico').toString();
                      final desc = (ex['descripcion_solicitud'] ?? ex['resultado'] ?? ex['observaciones'] ?? 'Sin descripción').toString();
                      final estRaw = (ex['estado_examen'] ?? ex['estatus'] ?? '').toString().toLowerCase();
                      final completado = estRaw.contains('completad') || estRaw.contains('realizad');
                      final urlsArchivos = _extraerUrlsArchivosExamen(ex);

                      final exConDatosPaciente = {
                        ...ex,
                        'paciente_id': h['paciente_id'],
                        'paciente_nombre': h['paciente_nombre'] ?? h['nombre'] ?? '',
                        'paciente_apellido': h['paciente_apellido'] ?? h['apellido'] ?? '',
                        'cedula': cedula,
                        'historia_id': h['id'],
                      };

                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: tema.surface,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: tema.borderSoft),
                        ),
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 10,
                          runSpacing: 6,
                          children: [
                            Text(
                              '$tipo: $desc',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: tema.textPrimary),
                            ),
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 6,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: completado ? Colors.green.shade100 : Colors.amber.shade100,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    completado ? 'REALIZADO / COMPLETADO' : 'PENDIENTE POR PROCESAR',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: completado ? Colors.green.shade900 : Colors.amber.shade900,
                                    ),
                                  ),
                                ),
                                if (urlsArchivos.isNotEmpty)
                                  TextButton.icon(
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    onPressed: () => _abrirArchivosExamen(
                                      'Estudio: $tipo',
                                      urlsArchivos,
                                      pacienteId: pacId,
                                      referenciaId: exId,
                                    ),
                                    icon: Icon(
                                      urlsArchivos.length == 1
                                          ? Icons.visibility_outlined
                                          : Icons.folder_copy_outlined,
                                      size: 15,
                                    ),
                                    label: Text(
                                      urlsArchivos.length == 1
                                          ? 'Ver Estudio'
                                          : 'Ver Archivos (${urlsArchivos.length})',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                Tooltip(
                                  message: 'Editar examen / actualizar resultados',
                                  child: IconButton(
                                    onPressed: () => _abrirDialogoAgregarExamen(examenEditar: exConDatosPaciente),
                                    icon: Icon(Icons.edit_outlined, size: 17, color: tema.primary),
                                    padding: const EdgeInsets.all(4),
                                    constraints: const BoxConstraints(),
                                  ),
                                ),
                                Tooltip(
                                  message: 'Eliminar examen',
                                  child: IconButton(
                                    onPressed: () => _confirmarYEliminarExamen(ex),
                                    icon: Icon(Icons.delete_outline, size: 17, color: Colors.red.shade700),
                                    padding: const EdgeInsets.all(4),
                                    constraints: const BoxConstraints(),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
              ],
            ),
          ),

          if (urlPdf.isNotEmpty) ...[
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: () => _abrirDocumentoConCacheOffline(
                  urlRemota: urlPdf,
                  pacienteId: pacId,
                  tipoDocumento: 'informe',
                  referenciaId: historiaId,
                ),
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                label: const Text('Descargar Informe Médico (.pdf)', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
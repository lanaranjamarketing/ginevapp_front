import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../core/api_service.dart';
import '../../core/connectivity_service.dart';
import '../../core/offline_database_service.dart';
import '../../core/offline_sync_service.dart';
import '../../core/theme_service.dart';

class CitasPacienteTab extends StatefulWidget {
  final Map usuario;
  final VoidCallback? onSolicitarNuevaCita;

  const CitasPacienteTab({
    super.key,
    required this.usuario,
    this.onSolicitarNuevaCita,
  });

  @override
  State<CitasPacienteTab> createState() => _CitasPacienteTabState();
}

class _CitasPacienteTabState extends State<CitasPacienteTab> {
  final ScrollController _timelineScrollCtrl = ScrollController();

  bool _cargando = true;
  bool _modoOffline = false;
  String? _error;
  final List _todasLasCitas = [];

  late DateTime _diaSeleccionado;
  DateTime? _filtroDesde;
  DateTime? _filtroHasta;
  String _filtroEstatus = '';

  static const _diasCortosEs = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];
  static const _mesesCortosEs = [
    'Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun',
    'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic',
  ];

  @override
  void initState() {
    super.initState();
    final ahora = DateTime.now();
    _diaSeleccionado = DateTime(ahora.year, ahora.month, ahora.day);
    OfflineSyncService.instance.addListener(_onSyncUpdated);
    _cargarCitas();
  }

  @override
  void dispose() {
    OfflineSyncService.instance.removeListener(_onSyncUpdated);
    _timelineScrollCtrl.dispose();
    super.dispose();
  }

  void _onSyncUpdated() {
    if (mounted &&
        !OfflineSyncService.instance.sincronizando &&
        ConnectivityService.instance.isOnline) {
      _cargarCitas();
    }
  }

  int _resolverPacienteId() {
    final raw = widget.usuario['user_id'] ??
        widget.usuario['paciente_id'] ??
        widget.usuario['id'] ??
        0;
    return int.tryParse(raw.toString()) ?? 0;
  }

  String _claveCacheCitas(int pacienteId) => 'citas_paciente_$pacienteId';

  String _claveCacheHistorias(int pacienteId) => 'historias_paciente_$pacienteId';

  Future<void> _guardarCacheCitasLocal(int pacienteId, List citas) async {
    if (kIsWeb || pacienteId <= 0) return;
    try {
      await OfflineDatabaseService.instance.guardarSnapshotGenerico(
        tabla: 'cache_citas',
        registro: {
          'clave': _claveCacheCitas(pacienteId),
          'usuario_id': pacienteId,
          'rol': 'paciente',
          'datos_json': jsonEncode(citas),
          'ultima_actualizacion': DateTime.now().toIso8601String(),
        },
      );
    } catch (_) {}
  }

  Future<List?> _leerCacheCitasLocal(int pacienteId) async {
    if (kIsWeb || pacienteId <= 0) return null;
    try {
      final snap = await OfflineDatabaseService.instance.obtenerSnapshotPorClave(
        tabla: 'cache_citas',
        columnaClave: 'clave',
        valorClave: _claveCacheCitas(pacienteId),
      );
      if (snap is Map && snap['datos_json'] != null) {
        final decoded = jsonDecode(snap['datos_json'].toString());
        if (decoded is List) {
          return decoded
              .whereType()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      }
    } catch (_) {}
    return null;
  }

  Future<void> _guardarCacheHistoriasLocal(int pacienteId, List historias) async {
    if (kIsWeb || pacienteId <= 0) return;
    try {
      await OfflineDatabaseService.instance.guardarSnapshotGenerico(
        tabla: 'cache_paciente_datos',
        registro: {
          'clave': _claveCacheHistorias(pacienteId),
          'paciente_id': pacienteId,
          'categoria': 'historias',
          'datos_json': jsonEncode(historias),
          'ultima_actualizacion': DateTime.now().toIso8601String(),
        },
      );
    } catch (_) {}
  }

  Future<List?> _leerCacheHistoriasLocal(int pacienteId) async {
    if (kIsWeb || pacienteId <= 0) return null;
    try {
      final snap = await OfflineDatabaseService.instance.obtenerSnapshotPorClave(
        tabla: 'cache_paciente_datos',
        columnaClave: 'clave',
        valorClave: _claveCacheHistorias(pacienteId),
      );
      if (snap is Map && snap['datos_json'] != null) {
        final decoded = jsonDecode(snap['datos_json'].toString());
        if (decoded is List) {
          return decoded
              .whereType()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      }
    } catch (_) {}
    return null;
  }

  String _claveFecha(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  DateTime? _parseFecha(dynamic raw) {
    if (raw == null) return null;
    final s = raw.toString().trim();
    if (s.isEmpty) return null;
    final soloFecha = s.split(' ').first.split('T').first;
    final partes = soloFecha.split('-');
    if (partes.length == 3) {
      final y = int.tryParse(partes[0]);
      final m = int.tryParse(partes[1]);
      final d = int.tryParse(partes[2]);
      if (y != null && m != null && d != null) {
        return DateTime(y, m, d);
      }
    }
    return DateTime.tryParse(s);
  }

  bool _esCitaFinanciada(Map cita) {
    if (cita['es_financiada'] == 1 ||
        cita['es_financiada'] == true ||
        cita['es_financiada']?.toString() == '1') {
      return true;
    }
    if (cita['es_financiado'] == 1 ||
        cita['es_financiado'] == true ||
        cita['es_financiado']?.toString() == '1') {
      return true;
    }
    if (cita['permite_cancelar'] == false ||
        cita['permite_cancelar']?.toString() == '0' ||
        cita['permite_cancelar']?.toString().toLowerCase() == 'false') {
      return true;
    }
    final montoFin = double.tryParse((cita['monto_financiado_usd'] ?? 0).toString()) ?? 0.0;
    if (montoFin > 0.009) return true;
    final cuotas = int.tryParse((cita['cuotas_semanales'] ?? 0).toString()) ?? 0;
    if (cuotas > 0) return true;
    if (cita['cuotas'] is List && (cita['cuotas'] as List).isNotEmpty) return true;
    return false;
  }

  DateTime _fechaMinimaReprogramacion(Map cita) {
    final ahora = DateTime.now();
    final hoy = DateTime(ahora.year, ahora.month, ahora.day);
    if (!_esCitaFinanciada(cita)) return hoy;

    final cuotas = int.tryParse((cita['cuotas_semanales'] ?? 0).toString()) ?? 0;
    if (cuotas <= 1) return hoy;

    final fechaBase = _parseFecha(
          cita['fecha_creacion'] ?? cita['created_at'] ?? cita['fecha_credito'],
        ) ??
        hoy;
    final minPorCuotas = fechaBase.add(Duration(days: (cuotas - 1) * 7));
    return minPorCuotas.isBefore(hoy) ? hoy : minPorCuotas;
  }

  String _nombreMedico(Map cita) {
    final combinado = (cita['medico_nombre'] ?? '').toString().trim();
    if (combinado.isNotEmpty) {
      return combinado.toLowerCase().startsWith('dr')
          ? combinado
          : 'Dr(a). $combinado';
    }
    final nom = (cita['m_nom'] ?? '').toString().trim();
    final ape = (cita['m_ape'] ?? cita['medico_apellido'] ?? '').toString().trim();
    final full = '$nom $ape'.trim();
    return full.isEmpty ? 'Especialista asignado' : 'Dr(a). $full';
  }

  void _aplicarListaCitasEnEstado(List lista, {required bool offline}) {
    DateTime fechaFoco = _diaSeleccionado;
    final hoy = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final futurasOrdenadas = lista.where((c) {
      final mapC = c as Map;
      final estado = (mapC['estado_cita'] ?? mapC['estado'] ?? '').toString().toLowerCase();
      final f = _parseFecha(mapC['fecha_cita'] ?? mapC['fecha']);
      return f != null && !f.isBefore(hoy) && estado != 'cancelada' && estado != 'cancelled';
    }).toList();

    futurasOrdenadas.sort((a, b) {
      final fa = _parseFecha((a as Map)['fecha_cita'] ?? (a)['fecha']) ?? hoy;
      final fb = _parseFecha((b as Map)['fecha_cita'] ?? (b)['fecha']) ?? hoy;
      return fa.compareTo(fb);
    });

    if (futurasOrdenadas.isNotEmpty) {
      final primeraMap = futurasOrdenadas.first as Map;
      final primera = _parseFecha(primeraMap['fecha_cita'] ?? primeraMap['fecha']);
      if (primera != null) fechaFoco = primera;
    }

    setState(() {
      _todasLasCitas.clear();
      _todasLasCitas.addAll(lista);
      _diaSeleccionado = fechaFoco;
      _modoOffline = offline;
      _error = null;
      _cargando = false;
    });
  }

  Future<void> _cargarCitas() async {
    final pacienteId = _resolverPacienteId();
    if (pacienteId <= 0) {
      setState(() {
        _cargando = false;
        _error = 'No se pudo identificar el paciente.';
      });
      return;
    }

    setState(() {
      _cargando = true;
      _error = null;
    });

    final cachePrevio = await _leerCacheCitasLocal(pacienteId);
    if (!mounted) return;
    if (cachePrevio != null && _todasLasCitas.isEmpty) {
      _aplicarListaCitasEnEstado(cachePrevio, offline: !ConnectivityService.instance.isOnline);
    }

    final hayRed = await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed) {
      if (!mounted) return;
      if (cachePrevio != null) {
        _aplicarListaCitasEnEstado(cachePrevio, offline: true);
      } else {
        setState(() {
          _modoOffline = true;
          _cargando = false;
          _error = null;
        });
      }
      return;
    }

    final res = await ApiService.obtenerCitasPaciente(pacienteId);
    if (!mounted) return;

    if (res is Map && res['status'] == 'success') {
      final rawList = res['data'] ?? res['citas'];
      final lista = <Map<String, dynamic>>[];
      if (rawList is List) {
        for (final item in rawList) {
          if (item is Map) {
            lista.add(Map<String, dynamic>.from(item));
          }
        }
      }
      await _guardarCacheCitasLocal(pacienteId, lista);
      if (!mounted) return;
      _aplicarListaCitasEnEstado(lista, offline: false);
    } else if (cachePrevio != null) {
      _aplicarListaCitasEnEstado(cachePrevio, offline: true);
    } else {
      setState(() {
        _cargando = false;
        _error = (res is Map ? res['mensaje']?.toString() : null) ??
            'No se pudieron cargar las citas.';
      });
    }
  }

  Map _conteoCitasPorDia() {
    final mapa = {};
    for (final item in _todasLasCitas) {
      final c = item as Map;
      final estado = (c['estado_cita'] ?? c['estado'] ?? '').toString().toLowerCase();
      if (estado == 'cancelada' || estado == 'cancelled') continue;
      final f = _parseFecha(c['fecha_cita'] ?? c['fecha']);
      if (f != null) {
        final key = _claveFecha(f);
        final actual = int.tryParse((mapa[key] ?? 0).toString()) ?? 0;
        mapa[key] = actual + 1;
      }
    }
    return mapa;
  }

  List get _citasFuturas {
    final hoy = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final lista = _todasLasCitas.where((item) {
      final c = item as Map;
      final estado = (c['estado_cita'] ?? c['estado'] ?? '').toString().toLowerCase();
      final f = _parseFecha(c['fecha_cita'] ?? c['fecha']);
      if (f == null) return false;
      return !f.isBefore(hoy) && estado != 'cancelada' && estado != 'cancelled';
    }).toList();

    lista.sort((a, b) {
      final ma = a as Map;
      final mb = b as Map;
      final fa = _parseFecha(ma['fecha_cita'] ?? ma['fecha']) ?? hoy;
      final fb = _parseFecha(mb['fecha_cita'] ?? mb['fecha']) ?? hoy;
      final cmp = fa.compareTo(fb);
      if (cmp != 0) return cmp;
      return (ma['hora_cita'] ?? '').toString().compareTo((mb['hora_cita'] ?? '').toString());
    });
    return lista;
  }

  List get _citasPasadasFiltradas {
    final hoy = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final lista = _todasLasCitas.where((item) {
      final c = item as Map;
      final estado = (c['estado_cita'] ?? c['estado'] ?? '').toString().toLowerCase();
      final f = _parseFecha(c['fecha_cita'] ?? c['fecha']);
      if (f == null) return false;

      final esPasadaOFinalizada = f.isBefore(hoy) ||
          estado == 'completada' ||
          estado == 'cancelada' ||
          estado == 'cancelled' ||
          estado == 'no_asistio';
      if (!esPasadaOFinalizada) return false;

      if (_filtroDesde != null && f.isBefore(_filtroDesde!)) return false;
      if (_filtroHasta != null && f.isAfter(_filtroHasta!)) return false;
      if (_filtroEstatus.isNotEmpty) {
        final normEstado = estado == 'cancelled' ? 'cancelada' : estado;
        if (normEstado != _filtroEstatus.toLowerCase()) return false;
      }
      return true;
    }).toList();

    lista.sort((a, b) {
      final ma = a as Map;
      final mb = b as Map;
      final fa = _parseFecha(ma['fecha_cita'] ?? ma['fecha']) ?? hoy;
      final fb = _parseFecha(mb['fecha_cita'] ?? mb['fecha']) ?? hoy;
      return fb.compareTo(fa);
    });
    return lista;
  }

  Future<void> _mostrarModalModificar(Map cita) async {
    final esFinanciada = _esCitaFinanciada(cita);
    final fechaMinima = _fechaMinimaReprogramacion(cita);
    final fechaInicial = _parseFecha(cita['fecha_cita'] ?? cita['fecha']) ?? fechaMinima;
    DateTime nuevaFecha = fechaInicial.isBefore(fechaMinima) ? fechaMinima : fechaInicial;

    final horaActual = (cita['hora_cita'] ?? '09:00').toString();
    final partesHora = horaActual.split(':');
    TimeOfDay nuevaHora = TimeOfDay(
      hour: int.tryParse(partesHora.isNotEmpty ? partesHora[0] : '9') ?? 9,
      minute: int.tryParse(partesHora.length > 1 ? partesHora[1] : '0') ?? 0,
    );

    final confirmado = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text(esFinanciada ? 'Reprogramar Cita Financiada' : 'Modificar Fecha y Hora'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Especialista: ${_nombreMedico(cita)}'),
              if (esFinanciada) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFF59E0B)),
                  ),
                  child: Text(
                    'Cita con financiamiento activo: puedes reprogramar a partir del ${_claveFecha(fechaMinima)} para cubrir tu plan de cuotas.',
                    style: const TextStyle(fontSize: 12, color: Color(0xFF92400E)),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today, size: 16),
                label: Text('Fecha: ${_claveFecha(nuevaFecha)}'),
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: nuevaFecha.isBefore(fechaMinima) ? fechaMinima : nuevaFecha,
                    firstDate: fechaMinima,
                    lastDate: DateTime.now().add(const Duration(days: 365)),
                  );
                  if (picked != null) {
                    setModalState(() => nuevaFecha = picked);
                  }
                },
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.access_time, size: 16),
                label: Text(
                  'Hora: ${nuevaHora.hour.toString().padLeft(2, '0')}:${nuevaHora.minute.toString().padLeft(2, '0')}',
                ),
                onPressed: () async {
                  final picked = await showTimePicker(context: ctx, initialTime: nuevaHora);
                  if (picked != null) {
                    setModalState(() => nuevaHora = picked);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cerrar')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Guardar Cambios')),
          ],
        ),
      ),
    );

    if (confirmado != true) return;

    final citaId = int.tryParse((cita['id'] ?? cita['cita_id'] ?? 0).toString()) ?? 0;
    final pacienteId = _resolverPacienteId();
    final fechaStr = _claveFecha(nuevaFecha);
    final horaStr =
        '${nuevaHora.hour.toString().padLeft(2, '0')}:${nuevaHora.minute.toString().padLeft(2, '0')}:00';
    final payload = {
      'cita_id': citaId,
      'id': citaId,
      'paciente_id': pacienteId,
      'fecha_cita': fechaStr,
      'hora_cita': horaStr,
    };

    final hayRed = await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed && !kIsWeb) {
      await OfflineSyncService.instance.encolarOperacion(
        tipoAccion: 'modificar_cita_paciente',
        payload: payload,
        endpoint: '/citas/paciente/modificar',
      );
      final actualizadas = _todasLasCitas.map((raw) {
        final m = Map<String, dynamic>.from(raw as Map);
        final idItem = int.tryParse((m['id'] ?? m['cita_id'] ?? 0).toString()) ?? 0;
        if (idItem == citaId) {
          m['fecha_cita'] = fechaStr;
          m['hora_cita'] = horaStr;
          m['pendiente_sync'] = true;
        }
        return m;
      }).toList();
      await _guardarCacheCitasLocal(pacienteId, actualizadas);
      if (!mounted) return;
      _aplicarListaCitasEnEstado(actualizadas, offline: true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sin conexión: cambio guardado localmente y se sincronizará al volver internet.'),
        ),
      );
      return;
    }

    final res = await ApiService.modificarCitaPaciente(payload);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text((res is Map ? res['mensaje']?.toString() : null) ?? 'Cita actualizada')),
    );
    _cargarCitas();
  }

  Future<void> _confirmarCancelarCita(Map cita) async {
    if (_esCitaFinanciada(cita)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Las citas con servicios financiados no admiten cancelación ni reembolso. Puedes reprogramar la fecha.',
          ),
        ),
      );
      return;
    }

    final seguro = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancelar Cita'),
        content: const Text('¿Estás segura de que deseas cancelar esta cita médica?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No, mantener')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sí, cancelar'),
          ),
        ],
      ),
    );

    if (seguro != true) return;

    final citaId = int.tryParse((cita['id'] ?? cita['cita_id'] ?? 0).toString()) ?? 0;
    final pacienteId = _resolverPacienteId();

    final hayRed = await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed && !kIsWeb) {
      await OfflineSyncService.instance.encolarOperacion(
        tipoAccion: 'cancelar_cita_paciente',
        payload: {
          'cita_id': citaId,
          'id': citaId,
          'paciente_id': pacienteId,
        },
        endpoint: '/citas/paciente/cancelar',
      );
      final actualizadas = _todasLasCitas.map((raw) {
        final m = Map<String, dynamic>.from(raw as Map);
        final idItem = int.tryParse((m['id'] ?? m['cita_id'] ?? 0).toString()) ?? 0;
        if (idItem == citaId) {
          m['estado_cita'] = 'cancelada';
          m['estado'] = 'cancelada';
          m['pendiente_sync'] = true;
        }
        return m;
      }).toList();
      await _guardarCacheCitasLocal(pacienteId, actualizadas);
      if (!mounted) return;
      _aplicarListaCitasEnEstado(actualizadas, offline: true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sin conexión: cancelación registrada localmente y pendiente de sincronizar.'),
        ),
      );
      return;
    }

    final res = await ApiService.cancelarCitaPaciente(citaId, pacienteId);
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text((res is Map ? res['mensaje']?.toString() : null) ?? 'Cita cancelada')),
    );
    _cargarCitas();
  }

  Future<void> _verResumenCita(Map cita) async {
    final pacienteId = _resolverPacienteId();
    List? listaHistorias;

    final hayRed = await ConnectivityService.instance.verificarConexionReal();
    if (hayRed) {
      final res = await ApiService.obtenerHistoriasPaciente(pacienteId);
      final rawHist = (res is Map) ? res['data'] : null;
      if (res is Map && res['status'] == 'success' && rawHist is List) {
        listaHistorias = rawHist
            .whereType()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        await _guardarCacheHistoriasLocal(pacienteId, listaHistorias);
      }
    }
    listaHistorias ??= await _leerCacheHistoriasLocal(pacienteId);

    if (!mounted) return;

    Map? historiaMatch;
    if (listaHistorias != null) {
      final medicoIdCita = (cita['medico_id'] ?? '').toString();
      final fechaCita = (cita['fecha_cita'] ?? cita['fecha'] ?? '').toString();
      for (final h in listaHistorias) {
        final mMatch = medicoIdCita.isEmpty || (h['medico_id'] ?? '').toString() == medicoIdCita;
        final fMatch = fechaCita.isEmpty ||
            (h['fecha_registro'] ?? h['fecha'] ?? '').toString().startsWith(fechaCita);
        if (mMatch && fMatch) {
          historiaMatch = Map.from(h);
          break;
        }
      }
    }

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Resumen de Consulta'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Fecha: ${(cita['fecha_cita'] ?? cita['fecha'] ?? '')} · ${(cita['hora_cita'] ?? '')}'),
              const SizedBox(height: 6),
              Text('Especialista: ${_nombreMedico(cita)}'),
              const SizedBox(height: 6),
              Text('Procedimiento: ${(cita['procedimiento'] ?? cita['servicio'] ?? 'Consulta médica')}'),
              const Divider(height: 20),
              if (historiaMatch != null) ...[
                const Text('Diagnóstico:', style: TextStyle(fontWeight: FontWeight.bold)),
                Text((historiaMatch['diagnostico'] ?? 'No especificado').toString()),
                const SizedBox(height: 10),
                const Text('Tratamiento / Récipes:', style: TextStyle(fontWeight: FontWeight.bold)),
                Text((historiaMatch['tratamiento'] ?? 'No especificado').toString()),
                const SizedBox(height: 10),
                const Text('Observaciones:', style: TextStyle(fontWeight: FontWeight.bold)),
                Text((historiaMatch['notas'] ?? 'Sin notas adicionales').toString()),
              ] else
                const Text('No hay notas clínicas detalladas registradas para esta consulta.'),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
        ],
      ),
    );
  }

  Widget _construirBotonesCabecera(AppThemeController tema) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: _cargarCitas,
          icon: const Icon(Icons.refresh, size: 17),
          label: const Text('Actualizar'),
        ),
        if (widget.onSolicitarNuevaCita != null)
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: tema.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: widget.onSolicitarNuevaCita,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Reservar Nueva Cita'),
          ),
      ],
    );
  }

  Widget _construirResumenCuotasCita(Map cita) {
    final montoFin = double.tryParse((cita['monto_financiado_usd'] ?? 0).toString()) ?? 0.0;
    final cuotasTotal = int.tryParse((cita['cuotas_semanales'] ?? 0).toString()) ?? 0;
    final cuotasLista = cita['cuotas'] is List ? cita['cuotas'] as List : [];

    int pagadas = 0;
    for (final q in cuotasLista) {
      if (q is Map && (q['estado'] ?? '').toString().toLowerCase() == 'pagada') {
        pagadas++;
      }
    }

    final totalMostrar = cuotasLista.isNotEmpty ? cuotasLista.length : cuotasTotal;
    final textoPlan = totalMostrar > 0
        ? 'Plan financiado: \$${montoFin.toStringAsFixed(2)} USD · $totalMostrar cuota(s)${cuotasLista.isNotEmpty ? ' ($pagadas pagadas)' : ''}'
        : 'Servicio financiado · No admite cancelación';

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFFCCFBF1),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              textoPlan,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF0F766E),
              ),
            ),
          ),
          const SizedBox(height: 3),
          const Text(
            'Cita financiada: no admite cancelación ni reembolso (solo reprogramación).',
            style: TextStyle(fontSize: 11, color: Color(0xFF92400E)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;

    if (_cargando) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: const Color(0xFFFEE2E2),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          _error!,
          style: const TextStyle(color: Color(0xFF991B1B), fontWeight: FontWeight.w600),
        ),
      );
    }

    final conteoPorDia = _conteoCitasPorDia();
    final citasDiaSeleccionado = _todasLasCitas.where((item) {
      final c = item as Map;
      final estado = (c['estado_cita'] ?? c['estado'] ?? '').toString().toLowerCase();
      if (estado == 'cancelada' || estado == 'cancelled') return false;
      final f = _parseFecha(c['fecha_cita'] ?? c['fecha']);
      return f != null && _claveFecha(f) == _claveFecha(_diaSeleccionado);
    }).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final esMovil = constraints.maxWidth < 620;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_modoOffline) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFF59E0B)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.cloud_off_rounded, size: 18, color: Color(0xFF92400E)),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Modo sin conexión: mostrando tus citas guardadas localmente.',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF92400E),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (esMovil) ...[
              Row(
                children: [
                  Icon(Icons.calendar_month_rounded, color: tema.primary, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Panel de Citas Médicas',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: tema.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _construirBotonesCabecera(tema),
            ] else
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(Icons.calendar_month_rounded, color: tema.primary, size: 22),
                      const SizedBox(width: 8),
                      Text(
                        'Panel de Citas Médicas',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                          color: tema.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  _construirBotonesCabecera(tema),
                ],
              ),
            const SizedBox(height: 18),
            _construirCalendarioInteractivoSuperior(tema, conteoPorDia, citasDiaSeleccionado),
            const SizedBox(height: 24),
            Text(
              'Próximas Citas Programadas (${_citasFuturas.length})',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: tema.primary),
            ),
            const SizedBox(height: 10),
            _construirListaCitasFuturas(tema, esMovil),
            const SizedBox(height: 28),
            Text(
              'Historial de Citas Pasadas (${_citasPasadasFiltradas.length})',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: tema.textSecondary),
            ),
            const SizedBox(height: 10),
            _construirFiltrosHistorial(tema),
            const SizedBox(height: 12),
            _construirListaCitasPasadas(tema, esMovil),
          ],
        );
      },
    );
  }

  Widget _construirCalendarioInteractivoSuperior(
    AppThemeController tema,
    Map conteoPorDia,
    List citasDiaSeleccionado,
  ) {
    final hoy = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final inicioVentana = hoy.subtract(const Duration(days: 7));
    const totalDias = 45;

    return Container(
      padding: const EdgeInsets.all(16),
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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Calendario Interactivo de Citas',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: tema.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Desliza los días y toca una fecha marcada para ver tus citas',
                      style: TextStyle(fontSize: 12, color: tema.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Deslizar izquierda',
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      final nuevoOffset = (_timelineScrollCtrl.offset - 260)
                          .clamp(0.0, _timelineScrollCtrl.position.maxScrollExtent);
                      _timelineScrollCtrl.animateTo(
                        nuevoOffset,
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeOut,
                      );
                    },
                    icon: const Icon(Icons.chevron_left),
                  ),
                  IconButton(
                    tooltip: 'Deslizar derecha',
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      final nuevoOffset = (_timelineScrollCtrl.offset + 260)
                          .clamp(0.0, _timelineScrollCtrl.position.maxScrollExtent);
                      _timelineScrollCtrl.animateTo(
                        nuevoOffset,
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeOut,
                      );
                    },
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 104,
            child: ListView.separated(
              controller: _timelineScrollCtrl,
              scrollDirection: Axis.horizontal,
              itemCount: totalDias,
              separatorBuilder: (context, index) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final fecha = inicioVentana.add(Duration(days: index));
                final clave = _claveFecha(fecha);
                final cantidad = int.tryParse((conteoPorDia[clave] ?? 0).toString()) ?? 0;
                final tieneCitas = cantidad > 0;
                final estaSeleccionado = clave == _claveFecha(_diaSeleccionado);
                final esHoy = clave == _claveFecha(hoy);

                Color fondo;
                Color borde;
                Color textoPrincipal;
                Color badgeBg;
                Color badgeTexto;

                if (estaSeleccionado) {
                  fondo = tema.primary;
                  borde = tema.primary;
                  textoPrincipal = Colors.white;
                  badgeBg = Colors.white.withValues(alpha: 0.22);
                  badgeTexto = Colors.white;
                } else if (tieneCitas) {
                  fondo = const Color(0xFFD1FAE5);
                  borde = const Color(0xFF10B981);
                  textoPrincipal = const Color(0xFF065F46);
                  badgeBg = const Color(0xFF059669);
                  badgeTexto = Colors.white;
                } else {
                  fondo = tema.surface;
                  borde = esHoy ? tema.primary.withValues(alpha: 0.5) : tema.borderSoft;
                  textoPrincipal = tema.textPrimary;
                  badgeBg = tema.background;
                  badgeTexto = tema.textSecondary;
                }

                final nombreDia = _diasCortosEs[(fecha.weekday - 1).clamp(0, 6)];
                final nombreMes = _mesesCortosEs[(fecha.month - 1).clamp(0, 11)];

                return InkWell(
                  onTap: () => setState(() => _diaSeleccionado = fecha),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 96,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                    decoration: BoxDecoration(
                      color: fondo,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: borde,
                        width: estaSeleccionado || tieneCitas ? 1.8 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          esHoy ? '$nombreDia · Hoy' : nombreDia,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: textoPrincipal.withValues(alpha: 0.85),
                          ),
                        ),
                        Text(
                          '${fecha.day} $nombreMes',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: textoPrincipal,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            tieneCitas
                                ? (cantidad == 1 ? '1 cita' : '$cantidad citas')
                                : 'Sin citas',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: badgeTexto,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: tema.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: tema.borderSoft),
            ),
            child: citasDiaSeleccionado.isEmpty
                ? Text(
                    'Día seleccionado (${_claveFecha(_diaSeleccionado)}): no tienes citas programadas.',
                    style: TextStyle(fontSize: 13, color: tema.textSecondary),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Citas del ${_claveFecha(_diaSeleccionado)} (${citasDiaSeleccionado.length}):',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: tema.primary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ...List<Widget>.from(
                        citasDiaSeleccionado.map((item) {
                          final mapCita = item as Map;
                          final hora = (mapCita['hora_cita'] ?? '').toString();
                          final doc = _nombreMedico(mapCita);
                          final proc = (mapCita['procedimiento'] ?? mapCita['servicio'] ?? 'Consulta')
                              .toString();
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Text(
                              '• ${hora.length >= 5 ? hora.substring(0, 5) : hora} — $doc ($proc)',
                              style: TextStyle(fontSize: 13, color: tema.textPrimary),
                            ),
                          );
                        }),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _construirListaCitasFuturas(AppThemeController tema, bool esMovil) {
    final futuras = _citasFuturas;
    if (futuras.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: tema.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: tema.borderSoft),
        ),
        child: Text(
          'No tienes citas futuras programadas.',
          textAlign: TextAlign.center,
          style: TextStyle(color: tema.textSecondary),
        ),
      );
    }

    return Column(
      children: List<Widget>.from(
        futuras.map((item) {
          final c = item as Map;
          final fechaStr = (c['fecha_cita'] ?? c['fecha'] ?? '').toString();
          final horaStr = (c['hora_cita'] ?? '').toString();
          final horaCorta = horaStr.length >= 5 ? horaStr.substring(0, 5) : horaStr;
          final medico = _nombreMedico(c);
          final esp = (c['medico_especialidad'] ?? c['especialidad'] ?? '').toString();
          final proc = (c['procedimiento'] ?? c['servicio'] ?? 'Consulta médica').toString();
          final monto =
              double.tryParse((c['total_usd'] ?? c['precio'] ?? c['monto_usd'] ?? 0).toString()) ??
                  0.0;
          final esFinanciada = _esCitaFinanciada(c);

          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: tema.background,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: esFinanciada ? const Color(0xFF0D9488) : tema.borderSoft,
              ),
            ),
            child: esMovil
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '$fechaStr · $horaCorta',
                            style: TextStyle(fontWeight: FontWeight.bold, color: tema.textPrimary),
                          ),
                          if (monto > 0)
                            Text(
                              '\$${monto.toStringAsFixed(2)}',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: tema.primary,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(medico, style: TextStyle(fontWeight: FontWeight.bold, color: tema.textPrimary)),
                      if (esp.isNotEmpty)
                        Text(esp, style: TextStyle(fontSize: 12, color: tema.textSecondary)),
                      const SizedBox(height: 4),
                      Text(proc, style: TextStyle(fontSize: 13, color: tema.textPrimary)),
                      if (esFinanciada) _construirResumenCuotasCita(c),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton(
                            onPressed: () => _mostrarModalModificar(c),
                            child: Text(
                              esFinanciada ? 'Reprogramar' : 'Modificar',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          if (!esFinanciada)
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFFDC2626),
                              ),
                              onPressed: () => _confirmarCancelarCita(c),
                              child: const Text('Cancelar', style: TextStyle(fontSize: 12)),
                            ),
                        ],
                      ),
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              fechaStr,
                              style: TextStyle(fontWeight: FontWeight.bold, color: tema.textPrimary),
                            ),
                            Text(
                              horaCorta,
                              style: TextStyle(fontSize: 13, color: tema.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              medico,
                              style: TextStyle(fontWeight: FontWeight.bold, color: tema.textPrimary),
                            ),
                            if (esp.isNotEmpty)
                              Text(esp, style: TextStyle(fontSize: 12, color: tema.textSecondary)),
                            const SizedBox(height: 4),
                            Text(proc, style: TextStyle(fontSize: 13, color: tema.textPrimary)),
                            if (esFinanciada) _construirResumenCuotasCita(c),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (monto > 0)
                            Text(
                              '\$${monto.toStringAsFixed(2)}',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: tema.primary,
                              ),
                            ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            children: [
                              OutlinedButton(
                                onPressed: () => _mostrarModalModificar(c),
                                child: Text(
                                  esFinanciada ? 'Reprogramar' : 'Modificar',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                              if (!esFinanciada)
                                OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: const Color(0xFFDC2626),
                                  ),
                                  onPressed: () => _confirmarCancelarCita(c),
                                  child: const Text('Cancelar', style: TextStyle(fontSize: 12)),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
          );
        }),
      ),
    );
  }

  Widget _construirFiltrosHistorial(AppThemeController tema) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          OutlinedButton.icon(
            icon: const Icon(Icons.date_range, size: 16),
            label: Text(_filtroDesde == null ? 'Desde' : 'Desde: ${_claveFecha(_filtroDesde!)}'),
            onPressed: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _filtroDesde ?? DateTime.now().subtract(const Duration(days: 30)),
                firstDate: DateTime(2020),
                lastDate: DateTime(2100),
              );
              if (d != null) setState(() => _filtroDesde = d);
            },
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.date_range, size: 16),
            label: Text(_filtroHasta == null ? 'Hasta' : 'Hasta: ${_claveFecha(_filtroHasta!)}'),
            onPressed: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _filtroHasta ?? DateTime.now(),
                firstDate: DateTime(2020),
                lastDate: DateTime(2100),
              );
              if (d != null) setState(() => _filtroHasta = d);
            },
          ),
          DropdownButton<String>(
            value: _filtroEstatus.isEmpty ? null : _filtroEstatus,
            hint: const Text('Estatus: Todos'),
            items: const [
              DropdownMenuItem(value: 'completada', child: Text('Completada')),
              DropdownMenuItem(value: 'cancelada', child: Text('Cancelada')),
              DropdownMenuItem(value: 'no_asistio', child: Text('No asistió')),
            ],
            onChanged: (v) => setState(() => _filtroEstatus = v ?? ''),
          ),
          TextButton(
            onPressed: () => setState(() {
              _filtroDesde = null;
              _filtroHasta = null;
              _filtroEstatus = '';
            }),
            child: const Text('Limpiar'),
          ),
        ],
      ),
    );
  }

  Widget _construirListaCitasPasadas(AppThemeController tema, bool esMovil) {
    final pasadas = _citasPasadasFiltradas;
    if (pasadas.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: tema.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: tema.borderSoft),
        ),
        child: Text(
          'No hay historial de citas pasadas registradas.',
          textAlign: TextAlign.center,
          style: TextStyle(color: tema.textSecondary),
        ),
      );
    }

    return Column(
      children: List<Widget>.from(
        pasadas.map((item) {
          final c = item as Map;
          final fechaStr = (c['fecha_cita'] ?? c['fecha'] ?? '').toString();
          final horaStr = (c['hora_cita'] ?? '').toString();
          final horaCorta = horaStr.length >= 5 ? horaStr.substring(0, 5) : horaStr;
          final medico = _nombreMedico(c);
          final proc = (c['procedimiento'] ?? c['servicio'] ?? 'Consulta médica').toString();
          final estado =
              (c['estado_nombre'] ?? c['estado_cita'] ?? c['estado'] ?? 'completada').toString();

          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: tema.background,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tema.borderSoft),
            ),
            child: esMovil
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '$fechaStr · $horaCorta',
                            style: TextStyle(fontWeight: FontWeight.bold, color: tema.textPrimary),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: tema.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              estado,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: tema.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(medico, style: TextStyle(fontWeight: FontWeight.bold, color: tema.textPrimary)),
                      Text(proc, style: TextStyle(fontSize: 13, color: tema.textSecondary)),
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: () => _verResumenCita(c),
                        child: const Text('Ver Resumen', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              fechaStr,
                              style: TextStyle(fontWeight: FontWeight.bold, color: tema.textPrimary),
                            ),
                            Text(
                              horaCorta,
                              style: TextStyle(fontSize: 12, color: tema.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              medico,
                              style: TextStyle(fontWeight: FontWeight.bold, color: tema.textPrimary),
                            ),
                            Text(proc, style: TextStyle(fontSize: 13, color: tema.textSecondary)),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: tema.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          estado,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: tema.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton(
                        onPressed: () => _verResumenCita(c),
                        child: const Text('Ver Resumen', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
          );
        }),
      ),
    );
  }
}
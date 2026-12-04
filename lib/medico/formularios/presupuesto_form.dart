// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../../core/web_utils.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../core/api_service.dart';
import '../../core/connectivity_service.dart';
import '../../core/offline_database_service.dart';
import '../../core/offline_sync_service.dart';
import '../../core/theme_service.dart';

class PresupuestoForm extends StatefulWidget {
  final int medicoId;
  final Map medico;
  final List pacientes;
  final List servicios;
  final double tasaBcv;
  final VoidCallback onVolver;
  final Future Function() onCargoRegistrado;

  const PresupuestoForm({
    super.key,
    required this.medicoId,
    required this.medico,
    required this.pacientes,
    required this.servicios,
    required this.tasaBcv,
    required this.onVolver,
    required this.onCargoRegistrado,
  });

  @override
  State createState() => _PresupuestoFormState();
}

class _PresupuestoFormState extends State<PresupuestoForm> {
  bool _esPacienteRegistrado = true;
  int _pacienteId = 0;
  int _buscadorKeyCounter = 0;

  final _buscadorPacienteCtrl = TextEditingController();
  bool _mostrarResultadosPaciente = false;

  final _nombreManualCtrl = TextEditingController();
  final _cedulaManualCtrl = TextEditingController();
  final _telefonoManualCtrl = TextEditingController();
  final _direccionManualCtrl = TextEditingController();
  final _observacionesCtrl = TextEditingController();

  final List _itemsSeleccionados = [];
  bool _guardandoPresupuesto = false;
  int _aprobandoPresupuestoId = 0;

  bool _cargandoHistorial = true;
  bool _modoOffline = false;
  String _errorHistorial = '';
  List _presupuestosHistorial = [];
  String _filtroEstatus = 'todos';
  DateTime? _filtroFechaDesde;
  DateTime? _filtroFechaHasta;
  final _buscadorHistorialCtrl = TextEditingController();
  int _ultimoPendientesSync = 0;

  String get _claveCachePresupuestos => 'presupuestos_medico_${widget.medicoId}';

  String _colorAHex(Color c) {
    final rgb = c.toARGB32() & 0x00FFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0')}';
  }

  void _onEstadoSyncCambiado() {
    if (!mounted || kIsWeb) return;
    final sync = OfflineSyncService.instance;
    if (!sync.sincronizando && sync.pendientesCount < _ultimoPendientesSync) {
      _ultimoPendientesSync = sync.pendientesCount;
      unawaited(_cargarHistorialPresupuestos());
    } else {
      _ultimoPendientesSync = sync.pendientesCount;
    }
  }

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      _ultimoPendientesSync = OfflineSyncService.instance.pendientesCount;
      OfflineSyncService.instance.addListener(_onEstadoSyncCambiado);
    }
    _cargarHistorialPresupuestos();
  }

  @override
  void dispose() {
    if (!kIsWeb) {
      OfflineSyncService.instance.removeListener(_onEstadoSyncCambiado);
    }
    _buscadorPacienteCtrl.dispose();
    _nombreManualCtrl.dispose();
    _cedulaManualCtrl.dispose();
    _telefonoManualCtrl.dispose();
    _direccionManualCtrl.dispose();
    _observacionesCtrl.dispose();
    _buscadorHistorialCtrl.dispose();
    super.dispose();
  }

  Future _cargarHistorialDesdeCacheLocal() async {
    if (kIsWeb || widget.medicoId <= 0) return;
    try {
      final snap = await OfflineDatabaseService.instance.obtenerSnapshotPorClave(
        tabla: 'cache_citas',
        columnaClave: 'clave',
        valorClave: _claveCachePresupuestos,
      );
      if (snap == null || snap['datos_json'] == null || !mounted) return;
      final decoded = jsonDecode(snap['datos_json'].toString());
      if (decoded is List && decoded.isNotEmpty) {
        setState(() {
          _presupuestosHistorial = List.from(decoded);
          _cargandoHistorial = false;
          _errorHistorial = '';
        });
      }
    } catch (_) {}
  }

  Future _persistirHistorialLocal() async {
    if (kIsWeb || widget.medicoId <= 0) return;
    try {
      final limpia = _presupuestosHistorial
          .whereType()
          .map((e) => Map.from(e as Map))
          .toList();
      await OfflineDatabaseService.instance.guardarSnapshotGenerico(
        tabla: 'cache_citas',
        registro: {
          'clave': _claveCachePresupuestos,
          'usuario_id': widget.medicoId,
          'rol': 'medico_presupuestos',
          'datos_json': jsonEncode(limpia),
          'ultima_actualizacion': DateTime.now().toIso8601String(),
        },
      );
    } catch (_) {}
  }

  void _limpiarFormulario() {
    setState(() {
      _pacienteId = 0;
      _buscadorKeyCounter++;
      _buscadorPacienteCtrl.clear();
      _mostrarResultadosPaciente = false;
      _nombreManualCtrl.clear();
      _cedulaManualCtrl.clear();
      _telefonoManualCtrl.clear();
      _direccionManualCtrl.clear();
      _observacionesCtrl.clear();
      _itemsSeleccionados.clear();
    });
  }

  Future _cargarHistorialPresupuestos() async {
    if (!mounted) return;
    if (_presupuestosHistorial.isEmpty) {
      setState(() {
        _cargandoHistorial = true;
        _errorHistorial = '';
      });
    }

    await _cargarHistorialDesdeCacheLocal();

    final hayRed = kIsWeb ? true : await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed) {
      if (!mounted) return;
      setState(() {
        _modoOffline = !kIsWeb;
        _cargandoHistorial = false;
        _errorHistorial = '';
      });
      return;
    }

    try {
      final uri = Uri.parse('${ApiService.baseUrl}/presupuestos').replace(
        queryParameters: {
          'medico_id': widget.medicoId.toString(),
          '_ts': DateTime.now().millisecondsSinceEpoch.toString(),
        },
      );
      final resp = await http.get(uri);
      if (!mounted) return;

      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        setState(() {
          _cargandoHistorial = false;
          _errorHistorial = 'Error HTTP ${resp.statusCode} al consultar presupuestos.';
        });
        return;
      }

      final data = jsonDecode(resp.body);
      if (data is Map && (data['status'] == 'success' || data['ok'] == true)) {
        final rawData = data['data'];
        List lista = const [];
        if (rawData is List) {
          lista = rawData;
        } else if (rawData is Map && rawData['presupuestos'] is List) {
          lista = rawData['presupuestos'] as List;
        } else if (data['presupuestos'] is List) {
          lista = data['presupuestos'] as List;
        }
        _presupuestosHistorial = List.from(lista);
        await _persistirHistorialLocal();
        if (!mounted) return;
        setState(() {
          _modoOffline = false;
          _cargandoHistorial = false;
          _errorHistorial = '';
        });
      } else if (data is List) {
        _presupuestosHistorial = List.from(data);
        await _persistirHistorialLocal();
        if (!mounted) return;
        setState(() {
          _modoOffline = false;
          _cargandoHistorial = false;
          _errorHistorial = '';
        });
      } else {
        setState(() {
          _cargandoHistorial = false;
          _errorHistorial = (data is Map ? data['mensaje']?.toString() : null) ??
              'Respuesta inválida al listar presupuestos.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _modoOffline = !kIsWeb;
        _cargandoHistorial = false;
        if (_presupuestosHistorial.isEmpty) {
          _errorHistorial = 'No se pudo cargar el historial de presupuestos: $e';
        }
      });
    }
  }

  List get _pacientesCoincidentes {
    final q = _buscadorPacienteCtrl.text.trim().toLowerCase();
    final lista = widget.pacientes.where((e) => e is Map).toList();
    if (q.isEmpty) return lista.take(15).toList();
    return lista.where((raw) {
      final p = raw as Map;
      final nom = '${p['nombre'] ?? ''} ${p['apellido'] ?? ''}'.toLowerCase();
      final ced = '${p['tipo_identificacion'] ?? 'V'}-${p['cedula'] ?? ''}'.toLowerCase();
      final cedSolo = (p['cedula'] ?? '').toString().toLowerCase();
      return nom.contains(q) || ced.contains(q) || cedSolo.contains(q);
    }).take(20).toList();
  }

  void _agregarServicio(Map serv) {
    final id = int.tryParse((serv['id'] ?? '0').toString()) ?? 0;
    final idx = _itemsSeleccionados.indexWhere((e) => (e as Map)['id'] == id);
    setState(() {
      if (idx >= 0) {
        final actual = _itemsSeleccionados[idx] as Map;
        actual['cantidad'] = ((actual['cantidad'] as int?) ?? 1) + 1;
      } else {
        _itemsSeleccionados.add({
          'id': id,
          'nombre': (serv['nombre_servicio'] ?? serv['nombre'] ?? 'Servicio').toString(),
          'descripcion': (serv['descripcion'] ?? '').toString(),
          'precio_usd': double.tryParse((serv['precio'] ?? serv['precio_usd'] ?? '0').toString()) ?? 0.0,
          'cantidad': 1,
        });
      }
    });
  }

  double get _totalUsd {
    double sum = 0.0;
    for (final raw in _itemsSeleccionados) {
      final item = raw as Map;
      final p = (item['precio_usd'] as double?) ?? 0.0;
      final c = (item['cantidad'] as int?) ?? 1;
      sum += (p * c);
    }
    return sum;
  }

  double get _totalBs => _totalUsd * widget.tasaBcv;

  Map _datosClienteActual() {
    if (_esPacienteRegistrado && _pacienteId > 0) {
      final encontrado = widget.pacientes.firstWhere(
        (p) => p is Map && (int.tryParse((p['user_id'] ?? p['id'] ?? '0').toString()) ?? 0) == _pacienteId,
        orElse: () => {},
      );
      if (encontrado is Map && encontrado.isNotEmpty) {
        final nom = '${encontrado['nombre'] ?? ''} ${encontrado['apellido'] ?? ''}'.trim();
        final ced = '${encontrado['tipo_identificacion'] ?? 'V'}-${encontrado['cedula'] ?? ''}';
        final tel = (encontrado['whatsapp'] ?? '').toString();
        final dir = '${encontrado['direccion_detalle'] ?? ''} ${encontrado['estado'] ?? ''}'.trim();
        return {
          'paciente_id': _pacienteId,
          'paciente_nombre': nom,
          'paciente_cedula': ced,
          'paciente_telefono': tel,
          'paciente_direccion': dir,
        };
      }
    }
    return {
      'paciente_id': 0,
      'paciente_nombre': _nombreManualCtrl.text.trim(),
      'paciente_cedula': _cedulaManualCtrl.text.trim(),
      'paciente_telefono': _telefonoManualCtrl.text.trim(),
      'paciente_direccion': _direccionManualCtrl.text.trim(),
    };
  }

  String _extraerDescripcionPresupuesto(Map pr) {
    final List partes = [];
    var items = pr['items'];
    final rawJson = pr['items_json'] ?? pr['detalle_json'];
    if (items is! List && rawJson != null) {
      try {
        final dec = jsonDecode(rawJson.toString());
        if (dec is List) items = dec;
      } catch (_) {}
    }
    if (items is List) {
      for (final raw in items) {
        if (raw is Map) {
          final cant = int.tryParse((raw['cantidad'] ?? '1').toString()) ?? 1;
          final nom = (raw['nombre'] ?? raw['nombre_servicio'] ?? '').toString().trim();
          if (nom.isNotEmpty) {
            partes.add('${cant}x $nom');
          }
        }
      }
    }
    final obs = (pr['observaciones'] ?? '').toString().trim();
    if (partes.isEmpty && obs.isNotEmpty) return obs;
    if (partes.isEmpty) return 'Servicios médicos presupuestados';
    final resumen = partes.join(', ');
    return obs.isNotEmpty ? '$resumen ($obs)' : resumen;
  }

  Future _guardarPresupuestoOfflineLocal(Map payload) async {
    await OfflineSyncService.instance.encolarOperacion(
      tipoAccion: 'crear_presupuesto',
      endpoint: '/presupuestos',
      metodo: 'POST',
      payload: Map<String, dynamic>.from(payload),
    );
    _ultimoPendientesSync = OfflineSyncService.instance.pendientesCount;

    final hoy = DateTime.now();
    final vence = hoy.add(const Duration(days: 3));
    final tempId = -hoy.millisecondsSinceEpoch;
    final numTemp = 'OFF-${hoy.millisecondsSinceEpoch.toString().substring(7)}';

    final presupuestoLocal = {
      'id': tempId,
      'numero_presupuesto': numTemp,
      'medico_id': widget.medicoId,
      'paciente_id': payload['paciente_id'],
      'paciente_nombre': payload['paciente_nombre'],
      'paciente_cedula': payload['paciente_cedula'],
      'paciente_telefono': payload['paciente_telefono'],
      'paciente_direccion': payload['paciente_direccion'],
      'fecha_emision': _fmtFecha(hoy),
      'fecha_vencimiento': _fmtFecha(vence),
      'total_usd': _totalUsd,
      'total_bs': _totalBs,
      'tasa_bcv': widget.tasaBcv,
      'observaciones': payload['observaciones'],
      'items': payload['items'],
      'estatus': 'pendiente',
      'pendiente_sync': 1,
    };

    setState(() {
      _presupuestosHistorial = [presupuestoLocal, ..._presupuestosHistorial];
      _guardandoPresupuesto = false;
      _modoOffline = true;
    });
    _limpiarFormulario();
    await _persistirHistorialLocal();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Sin conexión: presupuesto guardado offline. El PDF oficial se emitirá al sincronizar.'),
        backgroundColor: AppThemeController.instance.primary,
      ),
    );
  }

  Future _generarYGuardarPresupuesto() async {
    final tema = AppThemeController.instance;
    final cliente = _datosClienteActual();

    if ((cliente['paciente_nombre'] ?? '').toString().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Busque y seleccione un paciente o ingrese el nombre del solicitante.'),
          backgroundColor: Colors.red.shade700,
        ),
      );
      return;
    }

    if (_itemsSeleccionados.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Agregue al menos un servicio o combo al presupuesto.'),
          backgroundColor: Colors.red.shade700,
        ),
      );
      return;
    }

    final payload = {
      'medico_id': widget.medicoId,
      'paciente_id': cliente['paciente_id'],
      'paciente_nombre': cliente['paciente_nombre'],
      'paciente_cedula': cliente['paciente_cedula'],
      'paciente_telefono': cliente['paciente_telefono'],
      'paciente_direccion': cliente['paciente_direccion'],
      'tasa_bcv': widget.tasaBcv,
      'observaciones': _observacionesCtrl.text.trim(),
      'color_primario': _colorAHex(tema.primary),
      'items': _itemsSeleccionados.map((e) => Map.from(e as Map)).toList(),
    };

    setState(() => _guardandoPresupuesto = true);

    final hayRed = kIsWeb ? true : await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed && !kIsWeb) {
      await _guardarPresupuestoOfflineLocal(payload);
      return;
    }

    try {
      final resp = await http.post(
        Uri.parse('${ApiService.baseUrl}/presupuestos'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );
      final data = jsonDecode(resp.body);
      if (!mounted) return;
      setState(() => _guardandoPresupuesto = false);

      if (data is Map && data['status'] == 'success') {
        final pdfUrl = (data['url_pdf'] ?? data['pdf_url'] ?? '').toString();
        if (pdfUrl.isNotEmpty) {
          abrirUrlExterna(pdfUrl);
        }
        _limpiarFormulario();

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(data['mensaje'] ?? 'Presupuesto generado correctamente.'),
            backgroundColor: tema.primary,
          ),
        );
        await _cargarHistorialPresupuestos();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text((data is Map ? data['mensaje'] : null) ?? 'No se pudo generar el presupuesto.'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      if (!kIsWeb) {
        await _guardarPresupuestoOfflineLocal(payload);
        return;
      }
      setState(() => _guardandoPresupuesto = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al generar presupuesto: $e'), backgroundColor: Colors.red.shade700),
      );
    }
  }

  Future _aprobarYCargarPresupuestoDesdeTabla(Map presupuesto) async {
    final presId = int.tryParse((presupuesto['id'] ?? '0').toString()) ?? 0;
    final pacId = int.tryParse((presupuesto['paciente_id'] ?? '0').toString()) ?? 0;
    if (presId == 0) return;

    if (pacId <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Este presupuesto fue emitido a un visitante no registrado.'),
          backgroundColor: Colors.orange.shade800,
        ),
      );
      return;
    }

    if (presId < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Este presupuesto fue creado offline. Sincronízalo primero antes de cargarlo al DEBE.'),
          backgroundColor: Colors.amber.shade900,
        ),
      );
      return;
    }

    final hayRed = kIsWeb ? true : await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed && !kIsWeb) {
      await OfflineSyncService.instance.encolarOperacion(
        tipoAccion: 'aprobar_presupuesto',
        endpoint: '/presupuestos/$presId/aprobar',
        metodo: 'POST',
        payload: {
          'presupuesto_id': presId,
          'paciente_id': pacId,
          'tasa_bcv': widget.tasaBcv,
        },
      );
      _ultimoPendientesSync = OfflineSyncService.instance.pendientesCount;

      setState(() {
        for (int i = 0; i < _presupuestosHistorial.length; i++) {
          final item = _presupuestosHistorial[i];
          if (item is Map && int.tryParse((item['id'] ?? '0').toString()) == presId) {
            final copia = Map.from(item);
            copia['estatus'] = 'aprobado';
            copia['estado'] = 'aprobado';
            copia['pendiente_sync'] = 1;
            _presupuestosHistorial[i] = copia;
            break;
          }
        }
      });
      await _persistirHistorialLocal();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Sin conexión: aprobación del presupuesto guardada offline para sincronizar.'),
          backgroundColor: AppThemeController.instance.primary,
        ),
      );
      return;
    }

    setState(() => _aprobandoPresupuestoId = presId);
    try {
      final resp = await http.post(
        Uri.parse('${ApiService.baseUrl}/presupuestos/$presId/aprobar'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'paciente_id': pacId,
          'tasa_bcv': widget.tasaBcv,
        }),
      );
      final data = jsonDecode(resp.body);
      if (!mounted) return;
      setState(() => _aprobandoPresupuestoId = 0);

      if (data is Map && data['status'] == 'success') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(data['mensaje'] ?? 'Presupuesto aprobado y cargado al DEBE.'),
            backgroundColor: AppThemeController.instance.primary,
          ),
        );
        await _cargarHistorialPresupuestos();
        await widget.onCargoRegistrado();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text((data is Map ? data['mensaje'] : null) ?? 'No se pudo aprobar el presupuesto.'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _aprobandoPresupuestoId = 0);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al cargar presupuesto: $e'), backgroundColor: Colors.red.shade700),
      );
    }
  }

  Future _seleccionarPacienteYCargar(Map presupuesto) async {
    final tema = AppThemeController.instance;
    int pacSeleccionadoId = 0;
    final filtroDialogCtrl = TextEditingController();

    final confirmado = await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setStateDialog) {
            final q = filtroDialogCtrl.text.trim().toLowerCase();
            final candidatos = widget.pacientes.where((raw) {
              if (raw is! Map) return false;
              if (q.isEmpty) return true;
              final nom = '${raw['nombre'] ?? ''} ${raw['apellido'] ?? ''}'.toLowerCase();
              final ced = '${raw['cedula'] ?? ''}'.toLowerCase();
              return nom.contains(q) || ced.contains(q);
            }).take(15).toList();

            return AlertDialog(
              title: const Text('Asignar Paciente y Cargar al DEBE'),
              content: SizedBox(
                width: 440,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Este presupuesto se emitió como visitante (${presupuesto['paciente_nombre'] ?? ''}). Seleccione el paciente registrado al que se le cargará el monto en el DEBE financiero:',
                      style: TextStyle(fontSize: 13, color: tema.textSecondary),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: filtroDialogCtrl,
                      onChanged: (_) => setStateDialog(() {}),
                      decoration: InputDecoration(
                        labelText: 'Filtrar paciente por nombre o cédula',
                        prefixIcon: Icon(Icons.person_search, color: tema.primary),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 200,
                      child: ListView.builder(
                        itemCount: candidatos.length,
                        itemBuilder: (_, idx) {
                          final m = candidatos[idx] as Map;
                          final id = int.tryParse((m['user_id'] ?? m['id'] ?? '0').toString()) ?? 0;
                          final nom = '${m['nombre'] ?? ''} ${m['apellido'] ?? ''}'.trim();
                          final ced = '${m['tipo_identificacion'] ?? 'V'}-${m['cedula'] ?? ''}';
                          final seleccionado = id == pacSeleccionadoId;
                          return ListTile(
                            dense: true,
                            selected: seleccionado,
                            selectedTileColor: tema.primary.withValues(alpha: 0.12),
                            title: Text(nom, style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Text('CI: $ced'),
                            trailing: seleccionado ? Icon(Icons.check_circle, color: tema.primary) : null,
                            onTap: () => setStateDialog(() => pacSeleccionadoId = id),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: tema.primary, foregroundColor: Colors.white),
                  onPressed: pacSeleccionadoId > 0 ? () => Navigator.pop(ctx, true) : null,
                  child: const Text('Aprobar y Cargar al DEBE'),
                ),
              ],
            );
          },
        );
      },
    );

    filtroDialogCtrl.dispose();

    if (confirmado == true && pacSeleccionadoId > 0) {
      final copia = Map.from(presupuesto);
      copia['paciente_id'] = pacSeleccionadoId;
      await _aprobarYCargarPresupuestoDesdeTabla(copia);
    }
  }

  String _fmtFecha(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  List get _presupuestosFiltrados {
    final q = _buscadorHistorialCtrl.text.trim().toLowerCase();
    final hoyStr = _fmtFecha(DateTime.now());
    final desdeStr = _filtroFechaDesde != null ? _fmtFecha(_filtroFechaDesde!) : '';
    final hastaStr = _filtroFechaHasta != null ? _fmtFecha(_filtroFechaHasta!) : '';

    return _presupuestosHistorial.where((raw) {
      if (raw is! Map) return false;
      final fEmision = (raw['fecha_emision'] ?? '').toString().split(' ').first.split('T').first;
      final fVenc = (raw['fecha_vencimiento'] ?? '').toString().split(' ').first.split('T').first;
      final estDb = (raw['estatus'] ?? raw['estado'] ?? 'pendiente').toString().toLowerCase();
      final esAprobado = estDb == 'aprobado';
      final esVigente = !esAprobado && (fVenc.isEmpty || hoyStr.compareTo(fVenc) <= 0);

      if (_filtroEstatus == 'aprobado' && !esAprobado) return false;
      if (_filtroEstatus == 'vigente' && !esVigente) return false;
      if (_filtroEstatus == 'vencido' && (esAprobado || esVigente)) return false;

      if (desdeStr.isNotEmpty && fEmision.isNotEmpty && fEmision.compareTo(desdeStr) < 0) return false;
      if (hastaStr.isNotEmpty && fEmision.isNotEmpty && fEmision.compareTo(hastaStr) > 0) return false;

      if (q.isNotEmpty) {
        final numP = (raw['numero_presupuesto'] ?? '').toString().toLowerCase();
        final pac = (raw['paciente_nombre'] ?? '').toString().toLowerCase();
        final ced = (raw['paciente_cedula'] ?? '').toString().toLowerCase();
        final desc = _extraerDescripcionPresupuesto(raw).toLowerCase();
        if (!numP.contains(q) && !pac.contains(q) && !ced.contains(q) && !desc.contains(q)) {
          return false;
        }
      }

      return true;
    }).toList();
  }

  Widget _construirBotonesAccionFila({
    required Map pr,
    required int presId,
    required int pacId,
    required String numP,
    required String urlPdf,
    required bool esAprobado,
    required AppThemeController tema,
  }) {
    final cargandoEste = _aprobandoPresupuestoId == presId;
    final esOfflineLocal = presId < 0;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!esOfflineLocal) ...[
          Tooltip(
            message: 'Ver / Imprimir Presupuesto PDF',
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () {
                final destino = urlPdf.isNotEmpty
                    ? urlPdf
                    : '${ApiService.baseUrl.replaceAll('/api', '')}/validar-presupuesto?presupuesto=$numP';
                abrirUrlExterna(destino);
              },
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: tema.primary,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.picture_as_pdf_outlined, size: 18, color: Colors.white),
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
        if (esAprobado)
          Tooltip(
            message: 'Aprobado y cargado en el DEBE',
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.shade200),
              ),
              child: Icon(Icons.check_circle, size: 18, color: Colors.blue.shade800),
            ),
          )
        else
          Tooltip(
            message: 'Aprobar y Cargar al Debe',
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: cargandoEste
                  ? null
                  : () {
                      if (pacId > 0) {
                        _aprobarYCargarPresupuestoDesdeTabla(pr);
                      } else {
                        _seleccionarPacienteYCargar(pr);
                      }
                    },
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFF166534)),
                ),
                child: cargandoEste
                    ? const Padding(
                        padding: EdgeInsets.all(8),
                        child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF166534)),
                      )
                    : const Icon(
                        Icons.account_balance_wallet_outlined,
                        size: 18,
                        color: Color(0xFF166534),
                      ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final esMovil = MediaQuery.of(context).size.width <= 768;
    final historialVisibles = _presupuestosFiltrados;
    final pacientesSugeridos = _esPacienteRegistrado && _mostrarResultadosPaciente
        ? _pacientesCoincidentes
        : [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!kIsWeb && _modoOffline) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.amber.shade300),
            ),
            child: Row(
              children: [
                Icon(Icons.cloud_off_rounded, size: 18, color: Colors.amber.shade900),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Modo sin conexión · Los presupuestos creados se encolarán para emitir PDF oficial al recuperar internet.',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.amber.shade900),
                  ),
                ),
              ],
            ),
          ),
        ],

        Container(
          padding: EdgeInsets.all(esMovil ? 14 : 22),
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
                      Icon(Icons.request_quote_outlined, color: tema.primary, size: 24),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Generador de Presupuestos Médicos',
                          style: TextStyle(fontSize: esMovil ? 17 : 19, fontWeight: FontWeight.bold, color: tema.textPrimary),
                        ),
                      ),
                    ],
                  ),
                  OutlinedButton.icon(
                    onPressed: widget.onVolver,
                    icon: const Icon(Icons.arrow_back, size: 17),
                    label: const Text('Volver a Finanzas'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Los presupuestos se emiten con numeración correlativa, QR de validación y vigencia automática de 3 días.',
                style: TextStyle(fontSize: 13, color: tema.textSecondary),
              ),
              const Divider(height: 24),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Paciente Registrado'),
                    selected: _esPacienteRegistrado,
                    selectedColor: tema.primary.withValues(alpha: 0.18),
                    onSelected: (_) => setState(() => _esPacienteRegistrado = true),
                  ),
                  ChoiceChip(
                    label: const Text('Paciente Nuevo / Visitante'),
                    selected: !_esPacienteRegistrado,
                    selectedColor: tema.primary.withValues(alpha: 0.18),
                    onSelected: (_) => setState(() {
                      _esPacienteRegistrado = false;
                      _pacienteId = 0;
                      _buscadorKeyCounter++;
                      _buscadorPacienteCtrl.clear();
                      _mostrarResultadosPaciente = false;
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (_esPacienteRegistrado) ...[
                TextField(
                  key: ValueKey('buscador_pac_$_buscadorKeyCounter'),
                  controller: _buscadorPacienteCtrl,
                  onTap: () {
                    if (!_mostrarResultadosPaciente) {
                      setState(() => _mostrarResultadosPaciente = true);
                    }
                  },
                  onChanged: (_) {
                    setState(() {
                      _pacienteId = 0;
                      _mostrarResultadosPaciente = true;
                    });
                  },
                  decoration: InputDecoration(
                    labelText: 'Buscar Paciente por Nombre o Cédula *',
                    hintText: 'Escriba nombre, apellido o número de cédula...',
                    prefixIcon: Icon(Icons.person_search, color: tema.primary),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_pacienteId > 0)
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: Icon(Icons.check_circle, color: Colors.green.shade700, size: 20),
                          ),
                        if (_buscadorPacienteCtrl.text.isNotEmpty || _mostrarResultadosPaciente)
                          IconButton(
                            tooltip: 'Limpiar / Cerrar lista',
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () {
                              setState(() {
                                _buscadorPacienteCtrl.clear();
                                _pacienteId = 0;
                                _mostrarResultadosPaciente = false;
                              });
                            },
                          ),
                      ],
                    ),
                    filled: true,
                    fillColor: tema.background,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
                if (_mostrarResultadosPaciente)
                  Container(
                    margin: const EdgeInsets.only(top: 6),
                    constraints: const BoxConstraints(maxHeight: 220),
                    decoration: BoxDecoration(
                      color: tema.surface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: tema.primary.withValues(alpha: 0.45)),
                    ),
                    child: pacientesSugeridos.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(14),
                            child: Text(
                              'No se encontraron pacientes con ese criterio.',
                              style: TextStyle(color: tema.textSecondary, fontSize: 13),
                            ),
                          )
                        : ListView.separated(
                            shrinkWrap: true,
                            itemCount: pacientesSugeridos.length,
                            separatorBuilder: (_, __) => const Divider(height: 1),
                            itemBuilder: (_, index) {
                              final p = pacientesSugeridos[index] as Map;
                              final pid = int.tryParse((p['user_id'] ?? p['id'] ?? '0').toString()) ?? 0;
                              final nom = '${p['nombre'] ?? ''} ${p['apellido'] ?? ''}'.trim();
                              final ced = '${p['tipo_identificacion'] ?? 'V'}-${p['cedula'] ?? ''}';
                              final tel = (p['whatsapp'] ?? '').toString();
                              return ListTile(
                                dense: true,
                                leading: CircleAvatar(
                                  radius: 14,
                                  backgroundColor: tema.primary.withValues(alpha: 0.14),
                                  child: Icon(Icons.person, size: 15, color: tema.primary),
                                ),
                                title: Text(nom, style: const TextStyle(fontWeight: FontWeight.w600)),
                                subtitle: Text('CI: $ced${tel.isNotEmpty ? "  •  Tel: $tel" : ""}'),
                                onTap: () {
                                  setState(() {
                                    _pacienteId = pid;
                                    _buscadorPacienteCtrl.text = '$nom ($ced)';
                                    _mostrarResultadosPaciente = false;
                                  });
                                },
                              );
                            },
                          ),
                  ),
              ] else
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    SizedBox(
                      width: esMovil ? double.infinity : 280,
                      child: TextField(
                        controller: _nombreManualCtrl,
                        decoration: InputDecoration(
                          labelText: 'Nombre o Razón Social *',
                          filled: true,
                          fillColor: tema.background,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: esMovil ? double.infinity : 180,
                      child: TextField(
                        controller: _cedulaManualCtrl,
                        decoration: InputDecoration(
                          labelText: 'Cédula / RIF',
                          filled: true,
                          fillColor: tema.background,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: esMovil ? double.infinity : 180,
                      child: TextField(
                        controller: _telefonoManualCtrl,
                        decoration: InputDecoration(
                          labelText: 'Teléfono',
                          filled: true,
                          fillColor: tema.background,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: esMovil ? double.infinity : 280,
                      child: TextField(
                        controller: _direccionManualCtrl,
                        decoration: InputDecoration(
                          labelText: 'Dirección',
                          filled: true,
                          fillColor: tema.background,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 18),
              Text('Agregar Servicios o Combos al Presupuesto:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: tema.textPrimary)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: widget.servicios.map((raw) {
                  final s = Map.from(raw as Map);
                  if ((s['estado'] ?? 'activo') == 'inactivo') return const SizedBox.shrink();
                  final nom = (s['nombre_servicio'] ?? s['nombre'] ?? 'Servicio').toString();
                  final prec = double.tryParse((s['precio'] ?? s['precio_usd'] ?? '0').toString()) ?? 0.0;
                  return ActionChip(
                    avatar: Icon(Icons.add_circle, size: 17, color: tema.primary),
                    label: Text('$nom (\$${prec.toStringAsFixed(2)})'),
                    onPressed: () => _agregarServicio(s),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              if (_itemsSeleccionados.isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: tema.background,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: tema.borderSoft),
                  ),
                  child: Column(
                    children: [
                      ..._itemsSeleccionados.asMap().entries.map((entry) {
                        final idx = entry.key;
                        final it = entry.value as Map;
                        final cant = (it['cantidad'] as int?) ?? 1;
                        final pUsd = (it['precio_usd'] as double?) ?? 0.0;
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text('${it['nombre']} (\$${pUsd.toStringAsFixed(2)} c/u)',
                                    style: const TextStyle(fontWeight: FontWeight.w600)),
                              ),
                              IconButton(
                                icon: const Icon(Icons.remove_circle_outline, size: 19),
                                onPressed: () {
                                  setState(() {
                                    if (cant > 1) {
                                      it['cantidad'] = cant - 1;
                                    } else {
                                      _itemsSeleccionados.removeAt(idx);
                                    }
                                  });
                                },
                              ),
                              Text('$cant', style: const TextStyle(fontWeight: FontWeight.bold)),
                              IconButton(
                                icon: const Icon(Icons.add_circle_outline, size: 19),
                                onPressed: () => setState(() => it['cantidad'] = cant + 1),
                              ),
                              SizedBox(
                                width: 85,
                                child: Text(
                                  '\$${(pUsd * cant).toStringAsFixed(2)}',
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                      const Divider(),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          'TOTAL: \$${_totalUsd.toStringAsFixed(2)} USD  |  Bs. ${_totalBs.toStringAsFixed(2)}',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: tema.primary),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],
              TextField(
                controller: _observacionesCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Observaciones / Condiciones adicionales (opcional)',
                  filled: true,
                  fillColor: tema.background,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
              const SizedBox(height: 16),
              Align(
                alignment: esMovil ? Alignment.center : Alignment.centerRight,
                child: SizedBox(
                  width: esMovil ? double.infinity : null,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tema.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: _guardandoPresupuesto ? null : _generarYGuardarPresupuesto,
                    icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                    label: Text(
                      _guardandoPresupuesto ? 'Generando...' : 'Guardar y Generar Presupuesto PDF',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),

        Container(
          padding: EdgeInsets.all(esMovil ? 14 : 22),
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
                  Expanded(
                    child: Text(
                      'Historial de Presupuestos Generados',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: tema.textPrimary),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Actualizar tabla',
                    onPressed: _cargarHistorialPresupuestos,
                    icon: Icon(Icons.refresh, color: tema.primary),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ChoiceChip(
                    label: const Text('Todos'),
                    selected: _filtroEstatus == 'todos',
                    selectedColor: tema.primary.withValues(alpha: 0.18),
                    onSelected: (_) => setState(() => _filtroEstatus = 'todos'),
                  ),
                  ChoiceChip(
                    label: const Text('Vigentes'),
                    selected: _filtroEstatus == 'vigente',
                    selectedColor: Colors.green.shade100,
                    onSelected: (_) => setState(() => _filtroEstatus = 'vigente'),
                  ),
                  ChoiceChip(
                    label: const Text('Vencidos'),
                    selected: _filtroEstatus == 'vencido',
                    selectedColor: Colors.red.shade100,
                    onSelected: (_) => setState(() => _filtroEstatus = 'vencido'),
                  ),
                  ChoiceChip(
                    label: const Text('Aprobados'),
                    selected: _filtroEstatus == 'aprobado',
                    selectedColor: Colors.blue.shade100,
                    onSelected: (_) => setState(() => _filtroEstatus = 'aprobado'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _filtroFechaDesde ?? DateTime.now(),
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2035),
                      );
                      if (picked != null) setState(() => _filtroFechaDesde = picked);
                    },
                    icon: const Icon(Icons.date_range, size: 16),
                    label: Text(_filtroFechaDesde == null ? 'Desde: Todas' : 'Desde: ${_fmtFecha(_filtroFechaDesde!)}'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _filtroFechaHasta ?? DateTime.now(),
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2035),
                      );
                      if (picked != null) setState(() => _filtroFechaHasta = picked);
                    },
                    icon: const Icon(Icons.date_range, size: 16),
                    label: Text(_filtroFechaHasta == null ? 'Hasta: Todas' : 'Hasta: ${_fmtFecha(_filtroFechaHasta!)}'),
                  ),
                  if (_filtroFechaDesde != null || _filtroFechaHasta != null)
                    TextButton(
                      onPressed: () => setState(() {
                        _filtroFechaDesde = null;
                        _filtroFechaHasta = null;
                      }),
                      child: const Text('Limpiar fechas'),
                    ),
                  SizedBox(
                    width: esMovil ? double.infinity : 240,
                    child: TextField(
                      controller: _buscadorHistorialCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Buscar N°, paciente o servicio...',
                        prefixIcon: const Icon(Icons.search, size: 18),
                        isDense: true,
                        filled: true,
                        fillColor: tema.background,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              if (_cargandoHistorial)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: CircularProgressIndicator(color: tema.primary),
                  ),
                )
              else if (_errorHistorial.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Center(
                    child: Text(
                      _errorHistorial,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.red.shade700, fontWeight: FontWeight.w500),
                    ),
                  ),
                )
              else if (historialVisibles.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Text(
                      'No hay presupuestos que coincidan con los filtros seleccionados.',
                      style: TextStyle(color: tema.textSecondary, fontStyle: FontStyle.italic),
                    ),
                  ),
                )
              else if (esMovil)
                Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: tema.borderSoft),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: historialVisibles.length,
                    separatorBuilder: (_, __) => Divider(height: 1, color: tema.borderSoft),
                    itemBuilder: (_, idx) {
                      final pr = Map.from(historialVisibles[idx] as Map);
                      final presId = int.tryParse((pr['id'] ?? '0').toString()) ?? 0;
                      final pacId = int.tryParse((pr['paciente_id'] ?? '0').toString()) ?? 0;
                      final numP = (pr['numero_presupuesto'] ?? presId.toString().padLeft(6, '0')).toString();
                      final pac = (pr['paciente_nombre'] ?? 'Paciente').toString();
                      final ced = (pr['paciente_cedula'] ?? '').toString();
                      final desc = _extraerDescripcionPresupuesto(pr);
                      final fEmi = (pr['fecha_emision'] ?? '').toString();
                      final fVen = (pr['fecha_vencimiento'] ?? '').toString().split(' ').first.split('T').first;
                      final totUsd = double.tryParse((pr['total_usd'] ?? '0').toString()) ?? 0.0;
                      final tasaRow = double.tryParse((pr['tasa_bcv'] ?? '0').toString()) ?? 0.0;
                      final totBs = double.tryParse((pr['total_bs'] ?? '0').toString()) ??
                          (totUsd * (tasaRow > 0 ? tasaRow : widget.tasaBcv));
                      final urlPdf = (pr['url_pdf'] ?? pr['pdf_url'] ?? '').toString();
                      final estDb = (pr['estatus'] ?? pr['estado'] ?? 'pendiente').toString().toLowerCase();
                      final esPendienteSync = pr['pendiente_sync'] == 1 || pr['pendiente_sync'] == true;

                      final hoyStr = _fmtFecha(DateTime.now());
                      final esAprobado = estDb == 'aprobado';
                      final esVigente = !esAprobado && (fVen.isEmpty || hoyStr.compareTo(fVen) <= 0);

                      final String textoEstatus = esAprobado
                          ? 'APROBADO'
                          : (esVigente ? 'VIGENTE' : 'VENCIDO');
                      final Color bgEstatus = esAprobado
                          ? Colors.blue.shade100
                          : (esVigente ? Colors.green.shade100 : Colors.red.shade100);
                      final Color fgEstatus = esAprobado
                          ? Colors.blue.shade900
                          : (esVigente ? Colors.green.shade900 : Colors.red.shade900);

                      return Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Presupuesto N° $numP',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                        color: Color(0xFFDC2626),
                                      ),
                                    ),
                                    if (esPendienteSync) ...[
                                      const SizedBox(width: 6),
                                      Icon(Icons.cloud_upload_outlined, size: 16, color: Colors.amber.shade800),
                                    ],
                                  ],
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: bgEstatus,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    textoEstatus,
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: fgEstatus),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '$pac${ced.isNotEmpty ? " ($ced)" : ""}',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: tema.textPrimary),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              desc,
                              style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Emisión: $fEmi   •   Vence: $fVen',
                              style: TextStyle(fontSize: 11.5, color: tema.textSecondary),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Total: \$${totUsd.toStringAsFixed(2)} USD   |   Bs. ${totBs.toStringAsFixed(2)}',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: tema.primary),
                            ),
                            const SizedBox(height: 10),
                            _construirBotonesAccionFila(
                              pr: pr,
                              presId: presId,
                              pacId: pacId,
                              numP: numP,
                              urlPdf: urlPdf,
                              esAprobado: esAprobado,
                              tema: tema,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                )
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minWidth: constraints.maxWidth),
                        child: DataTable(
                          headingRowColor: WidgetStatePropertyAll(tema.primary.withValues(alpha: 0.08)),
                          columnSpacing: 14,
                          horizontalMargin: 10,
                          dataRowMinHeight: 54,
                          dataRowMaxHeight: 82,
                          columns: const [
                            DataColumn(label: Text('N° Presupuesto', style: TextStyle(fontWeight: FontWeight.bold))),
                            DataColumn(label: Text('Emisión', style: TextStyle(fontWeight: FontWeight.bold))),
                            DataColumn(label: Text('Vencimiento', style: TextStyle(fontWeight: FontWeight.bold))),
                            DataColumn(label: Text('Paciente / Cédula', style: TextStyle(fontWeight: FontWeight.bold))),
                            DataColumn(label: Text('Descripción', style: TextStyle(fontWeight: FontWeight.bold))),
                            DataColumn(label: Text('Total USD', style: TextStyle(fontWeight: FontWeight.bold)), numeric: true),
                            DataColumn(label: Text('Total Bs.', style: TextStyle(fontWeight: FontWeight.bold)), numeric: true),
                            DataColumn(label: Text('Estatus', style: TextStyle(fontWeight: FontWeight.bold))),
                            DataColumn(label: Text('Acciones', style: TextStyle(fontWeight: FontWeight.bold))),
                          ],
                          rows: historialVisibles.map((raw) {
                            final pr = Map.from(raw as Map);
                            final presId = int.tryParse((pr['id'] ?? '0').toString()) ?? 0;
                            final pacId = int.tryParse((pr['paciente_id'] ?? '0').toString()) ?? 0;
                            final numP = (pr['numero_presupuesto'] ?? presId.toString().padLeft(6, '0')).toString();
                            final pac = (pr['paciente_nombre'] ?? 'Paciente').toString();
                            final ced = (pr['paciente_cedula'] ?? '').toString();
                            final desc = _extraerDescripcionPresupuesto(pr);
                            final fEmi = (pr['fecha_emision'] ?? '').toString();
                            final fVen = (pr['fecha_vencimiento'] ?? '').toString().split(' ').first.split('T').first;
                            final totUsd = double.tryParse((pr['total_usd'] ?? '0').toString()) ?? 0.0;
                            final tasaRow = double.tryParse((pr['tasa_bcv'] ?? '0').toString()) ?? 0.0;
                            final totBs = double.tryParse((pr['total_bs'] ?? '0').toString()) ??
                                (totUsd * (tasaRow > 0 ? tasaRow : widget.tasaBcv));
                            final urlPdf = (pr['url_pdf'] ?? pr['pdf_url'] ?? '').toString();
                            final estDb = (pr['estatus'] ?? pr['estado'] ?? 'pendiente').toString().toLowerCase();
                            final esPendienteSync = pr['pendiente_sync'] == 1 || pr['pendiente_sync'] == true;

                            final hoyStr = _fmtFecha(DateTime.now());
                            final esAprobado = estDb == 'aprobado';
                            final esVigente = !esAprobado && (fVen.isEmpty || hoyStr.compareTo(fVen) <= 0);

                            final String textoEstatus = esAprobado
                                ? 'APROBADO'
                                : (esVigente ? 'VIGENTE' : 'VENCIDO');
                            final Color bgEstatus = esAprobado
                                ? Colors.blue.shade100
                                : (esVigente ? Colors.green.shade100 : Colors.red.shade100);
                            final Color fgEstatus = esAprobado
                                ? Colors.blue.shade900
                                : (esVigente ? Colors.green.shade900 : Colors.red.shade900);

                            return DataRow(
                              cells: [
                                DataCell(
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'N° $numP',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFFDC2626),
                                        ),
                                      ),
                                      if (esPendienteSync) ...[
                                        const SizedBox(width: 5),
                                        Icon(Icons.cloud_upload_outlined, size: 15, color: Colors.amber.shade800),
                                      ],
                                    ],
                                  ),
                                ),
                                DataCell(Text(fEmi)),
                                DataCell(Text(fVen)),
                                DataCell(
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 190),
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          pac,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontWeight: FontWeight.w600),
                                        ),
                                        if (ced.isNotEmpty)
                                          Text(ced, style: TextStyle(fontSize: 11, color: tema.textSecondary)),
                                      ],
                                    ),
                                  ),
                                ),
                                DataCell(
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(minWidth: 160, maxWidth: 250),
                                    child: Text(
                                      desc,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 12.5, color: tema.textPrimary),
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Text(
                                    '\$${totUsd.toStringAsFixed(2)}',
                                    style: TextStyle(fontWeight: FontWeight.bold, color: tema.primary),
                                  ),
                                ),
                                DataCell(Text('Bs. ${totBs.toStringAsFixed(2)}')),
                                DataCell(
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: bgEstatus,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      textoEstatus,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: fgEstatus,
                                      ),
                                    ),
                                  ),
                                ),
                                DataCell(
                                  _construirBotonesAccionFila(
                                    pr: pr,
                                    presId: presId,
                                    pacId: pacId,
                                    numP: numP,
                                    urlPdf: urlPdf,
                                    esAprobado: esAprobado,
                                    tema: tema,
                                  ),
                                ),
                              ],
                            );
                          }).toList(),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }
}
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../../core/api_service.dart';
import '../../core/connectivity_service.dart';
import '../../core/offline_database_service.dart';
import '../../core/offline_sync_service.dart';
import '../../core/theme_service.dart';

class ServiciosMedicoTab extends StatefulWidget {
  final Map usuario;

  const ServiciosMedicoTab({
    super.key,
    required this.usuario,
  });

  @override
  State<ServiciosMedicoTab> createState() => _ServiciosMedicoTabState();
}

class _ServiciosMedicoTabState extends State<ServiciosMedicoTab> {
  bool _cargando = true;
  bool _modoOffline = false;
  bool _guardando = false;
  bool _mostrarFormulario = false;

  List<dynamic> _items = [];
  int? _editandoId;
  int _ultimoPendientesSync = 0;

  // Controladores de formulario
  String _tipoSeleccionado = 'servicio'; // 'servicio' | 'combo'
  final _nombreCtrl = TextEditingController();
  final _descripcionCtrl = TextEditingController();
  final _precioCtrl = TextEditingController(text: '0.00');
  bool _permiteFinanciamiento = false;
  final _cuotasCtrl = TextEditingController(text: '3');
  final String _frecuenciaCuotas = 'semanal';
  final Set<int> _comboServiciosIds = {};

  int get _medicoId {
    final uid = int.tryParse((widget.usuario['user_id'] ?? '0').toString()) ?? 0;
    if (uid > 0) return uid;
    return int.tryParse((widget.usuario['id'] ?? '0').toString()) ?? 0;
  }

  String get _claveCacheServicios => 'servicios_medico_$_medicoId';

  List<dynamic> get _serviciosIndividuales =>
      _items.where((e) => e is Map && (e['tipo'] ?? 'servicio').toString() == 'servicio').toList();

  void _onEstadoSyncCambiado() {
    if (!mounted || kIsWeb) return;
    final sync = OfflineSyncService.instance;
    if (!sync.sincronizando && sync.pendientesCount < _ultimoPendientesSync) {
      _ultimoPendientesSync = sync.pendientesCount;
      unawaited(_cargarServicios());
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
    _cargarServicios();
  }

  @override
  void dispose() {
    if (!kIsWeb) {
      OfflineSyncService.instance.removeListener(_onEstadoSyncCambiado);
    }
    _nombreCtrl.dispose();
    _descripcionCtrl.dispose();
    _precioCtrl.dispose();
    _cuotasCtrl.dispose();
    super.dispose();
  }

  bool _itemPermiteFinanciamiento(Map item) {
    final raw = item['permite_financiamiento'];
    if (raw is bool) return raw;
    final s = (raw ?? '0').toString().toLowerCase().trim();
    return s == '1' || s == 'true' || s == 'si' || s == 'sí';
  }

  int _itemCantidadCuotas(Map item) {
    final c = int.tryParse((item['cantidad_cuotas'] ?? '1').toString()) ?? 1;
    return c < 1 ? 1 : c;
  }

  Future<void> _cargarDesdeCacheLocal() async {
    if (kIsWeb || _medicoId <= 0) return;
    try {
      final snap = await OfflineDatabaseService.instance.obtenerSnapshotPorClave(
        tabla: 'cache_citas',
        columnaClave: 'clave',
        valorClave: _claveCacheServicios,
      );
      if (snap == null || snap['datos_json'] == null || !mounted) return;
      final decoded = jsonDecode(snap['datos_json'].toString());
      if (decoded is List && decoded.isNotEmpty) {
        setState(() {
          _items = List<dynamic>.from(decoded);
          _cargando = false;
        });
      }
    } catch (_) {}
  }

  Future<void> _persistirSnapshotServiciosLocal() async {
    if (kIsWeb || _medicoId <= 0) return;
    try {
      final limpia = _items
          .whereType()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      await OfflineDatabaseService.instance.guardarSnapshotGenerico(
        tabla: 'cache_citas',
        registro: {
          'clave': _claveCacheServicios,
          'usuario_id': _medicoId,
          'rol': 'medico_servicios',
          'datos_json': jsonEncode(limpia),
          'ultima_actualizacion': DateTime.now().toIso8601String(),
        },
      );
    } catch (_) {}
  }

  Future<void> _cargarServicios() async {
    if (_items.isEmpty) {
      setState(() => _cargando = true);
    }

    await _cargarDesdeCacheLocal();

    final hayRed = kIsWeb ? true : await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed) {
      if (!mounted) return;
      setState(() {
        _modoOffline = !kIsWeb;
        _cargando = false;
      });
      return;
    }

    dynamic res;
    bool falloRed = false;
    try {
      res = await ApiService.obtenerServiciosMedico(_medicoId);
    } catch (_) {
      falloRed = true;
    }
    if (!mounted) return;

    if (res is Map && res['status'] == 'success' && res['data'] is List) {
      _items = List<dynamic>.from(res['data']);
      await _persistirSnapshotServiciosLocal();
      setState(() {
        _modoOffline = false;
        _cargando = false;
      });
    } else {
      falloRed = true;
      setState(() {
        _modoOffline = !kIsWeb && falloRed;
        _cargando = false;
      });
    }
  }

  void _notificar(String msg, {bool esError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: esError ? Colors.red.shade700 : AppThemeController.instance.primary,
      ),
    );
  }

  void _abrirNuevoFormulario() {
    setState(() {
      _editandoId = null;
      _tipoSeleccionado = 'servicio';
      _nombreCtrl.clear();
      _descripcionCtrl.clear();
      _precioCtrl.text = '0.00';
      _permiteFinanciamiento = false;
      _cuotasCtrl.text = '3';
      _comboServiciosIds.clear();
      _mostrarFormulario = true;
    });
  }

  void _editarItem(Map item) {
    final rawCombo = item['items_combo'];
    final ids = <int>{};
    if (rawCombo is List) {
      for (final x in rawCombo) {
        final parsed = int.tryParse(x.toString());
        if (parsed != null && parsed > 0) ids.add(parsed);
      }
    }

    final permiteFin = _itemPermiteFinanciamiento(item);
    final cuotas = _itemCantidadCuotas(item);

    setState(() {
      _editandoId = int.tryParse(item['id'].toString());
      _tipoSeleccionado = (item['tipo'] ?? 'servicio').toString();
      _nombreCtrl.text = (item['nombre_servicio'] ?? '').toString();
      _descripcionCtrl.text = (item['descripcion'] ?? '').toString();
      final p = double.tryParse((item['precio'] ?? '0').toString()) ?? 0.0;
      _precioCtrl.text = p.toStringAsFixed(2);
      _permiteFinanciamiento = permiteFin;
      _cuotasCtrl.text = (permiteFin && cuotas >= 1) ? cuotas.toString() : '3';
      _comboServiciosIds
        ..clear()
        ..addAll(ids);
      _mostrarFormulario = true;
    });
  }

  void _cancelarFormulario() {
    setState(() {
      _editandoId = null;
      _mostrarFormulario = false;
    });
  }

  Future<void> _guardarServicioOfflineLocal(Map<String, dynamic> payload) async {
    final payloadCola = Map<String, dynamic>.from(payload);
    // Si es un ID temporal negativo creado offline, no lo enviamos como ID existente al servidor
    if (_editandoId != null && _editandoId! < 0) {
      payloadCola.remove('id');
    }

    await OfflineSyncService.instance.encolarOperacion(
      tipoAccion: 'guardar_servicio',
      endpoint: '/servicios',
      metodo: 'POST',
      payload: payloadCola,
    );
    _ultimoPendientesSync = OfflineSyncService.instance.pendientesCount;

    final int idFinal = _editandoId ?? -DateTime.now().millisecondsSinceEpoch;
    final registroLocal = <String, dynamic>{
      ...payload,
      'id': idFinal,
      'estado': 'activo',
      'pendiente_sync': 1,
    };

    setState(() {
      if (_editandoId != null) {
        final idx = _items.indexWhere(
          (e) => e is Map && int.tryParse((e['id'] ?? '0').toString()) == _editandoId,
        );
        if (idx >= 0) {
          final anterior = Map<String, dynamic>.from(_items[idx] as Map);
          registroLocal['estado'] = anterior['estado'] ?? 'activo';
          _items[idx] = registroLocal;
        } else {
          _items = [registroLocal, ..._items];
        }
      } else {
        _items = [registroLocal, ..._items];
      }
      _editandoId = null;
      _mostrarFormulario = false;
      _modoOffline = true;
    });

    await _persistirSnapshotServiciosLocal();
    _notificar('Sin conexión: servicio guardado offline y encolado para sincronizar');
  }

  Future<void> _guardarServicio() async {
    final nombre = _nombreCtrl.text.trim();
    if (nombre.isEmpty) {
      _notificar('El nombre del servicio o combo es obligatorio', esError: true);
      return;
    }

    if (_tipoSeleccionado == 'combo' && _comboServiciosIds.isEmpty) {
      _notificar('Seleccione al menos un servicio individual para el combo', esError: true);
      return;
    }

    final precioVal = double.tryParse(_precioCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;
    final cuotasIngresadas = int.tryParse(_cuotasCtrl.text.trim()) ?? 1;
    final cuotasFinales = _permiteFinanciamiento ? (cuotasIngresadas < 1 ? 1 : cuotasIngresadas) : 1;

    if (_permiteFinanciamiento && cuotasFinales < 2) {
      _notificar('Si el servicio es financiado, indique al menos 2 cuotas semanales', esError: true);
      return;
    }

    final payload = <String, dynamic>{
      if (_editandoId != null) 'id': _editandoId,
      'medico_id': _medicoId,
      'tipo': _tipoSeleccionado,
      'nombre_servicio': nombre,
      'descripcion': _descripcionCtrl.text.trim(),
      'precio': precioVal,
      'permite_financiamiento': _permiteFinanciamiento ? 1 : 0,
      'cantidad_cuotas': cuotasFinales,
      'frecuencia_cuotas': _frecuenciaCuotas,
      'items_combo': _tipoSeleccionado == 'combo' ? _comboServiciosIds.toList() : <int>[],
    };

    setState(() => _guardando = true);

    final hayRed = kIsWeb ? true : await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed && !kIsWeb) {
      setState(() => _guardando = false);
      await _guardarServicioOfflineLocal(payload);
      return;
    }

    dynamic res;
    try {
      res = await ApiService.guardarServicioMedico(payload);
    } catch (_) {
      res = null;
    }
    if (!mounted) return;
    setState(() => _guardando = false);

    if (res is Map && res['status'] == 'success') {
      _notificar((res['mensaje'] ?? 'Guardado correctamente').toString());
      _cancelarFormulario();
      setState(() => _modoOffline = false);
      await _cargarServicios();
    } else if (!kIsWeb && (res == null || (res is Map && (res['mensaje'] ?? '').toString().contains('Error de conexión')))) {
      await _guardarServicioOfflineLocal(payload);
    } else {
      _notificar(((res is Map ? res['mensaje'] : null) ?? 'Error al guardar registro').toString(), esError: true);
    }
  }

  Future<void> _cambiarEstado(Map item, bool activo) async {
    final id = int.tryParse((item['id'] ?? '0').toString()) ?? 0;
    if (id == 0) return;

    final nuevoEstado = activo ? 'activo' : 'inactivo';
    setState(() {
      item['estado'] = nuevoEstado;
      if (!kIsWeb) item['pendiente_sync'] = 1;
    });
    await _persistirSnapshotServiciosLocal();

    final hayRed = kIsWeb ? true : await ConnectivityService.instance.verificarConexionReal();
    if (hayRed && id > 0) {
      dynamic res;
      try {
        res = await ApiService.cambiarEstadoServicioMedico(id, _medicoId, nuevoEstado);
      } catch (_) {
        res = null;
      }

      if (res is Map && res['status'] == 'success') {
        if (mounted) {
          setState(() => item['pendiente_sync'] = 0);
          await _persistirSnapshotServiciosLocal();
        }
        return;
      }
    }

    if (!kIsWeb && id > 0) {
      await OfflineSyncService.instance.encolarOperacion(
        tipoAccion: 'cambiar_estado_servicio',
        endpoint: '/servicios/estado',
        metodo: 'POST',
        payload: {
          'id': id,
          'medico_id': _medicoId,
          'estado': nuevoEstado,
        },
      );
      _ultimoPendientesSync = OfflineSyncService.instance.pendientesCount;
      _notificar('Estatus "$nuevoEstado" guardado offline para sincronizar');
    } else if (kIsWeb) {
      _notificar('No se pudo cambiar el estatus', esError: true);
      await _cargarServicios();
    }
  }

  Future<void> _confirmarEliminar(Map item) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar registro'),
        content: Text('¿Estás seguro de eliminar "${item['nombre_servicio']}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade600, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmar != true) return;

    final id = int.tryParse((item['id'] ?? '0').toString()) ?? 0;

    final hayRed = kIsWeb ? true : await ConnectivityService.instance.verificarConexionReal();
    if (hayRed && id > 0) {
      dynamic res;
      try {
        res = await ApiService.eliminarServicioMedico(id, _medicoId);
      } catch (_) {
        res = null;
      }
      if (!mounted) return;

      if (res is Map && res['status'] == 'success') {
        _notificar((res['mensaje'] ?? 'Registro eliminado').toString());
        await _cargarServicios();
        return;
      } else if (kIsWeb) {
        _notificar(((res is Map ? res['mensaje'] : null) ?? 'Error al eliminar').toString(), esError: true);
        return;
      }
    }

    if (!kIsWeb) {
      setState(() {
        _items.removeWhere((e) => e is Map && int.tryParse((e['id'] ?? '0').toString()) == id);
      });
      await _persistirSnapshotServiciosLocal();

      if (id > 0) {
        await OfflineSyncService.instance.encolarOperacion(
          tipoAccion: 'eliminar_servicio',
          endpoint: '/servicios',
          metodo: 'DELETE',
          payload: {
            'id': id,
            'medico_id': _medicoId,
          },
        );
        _ultimoPendientesSync = OfflineSyncService.instance.pendientesCount;
      }
      _notificar('Registro eliminado localmente (se sincronizará al recuperar red)');
    }
  }

  String _obtenerDetalleCombo(Map item) {
    final raw = item['items_combo'];
    if (raw is! List || raw.isEmpty) return '';
    final nombres = <String>[];
    for (final idRaw in raw) {
      final idBuscado = int.tryParse(idRaw.toString());
      final encontrado = _items.firstWhere(
        (e) => e is Map && int.tryParse((e['id'] ?? '0').toString()) == idBuscado,
        orElse: () => null,
      );
      if (encontrado != null) {
        nombres.add((encontrado['nombre_servicio'] ?? '').toString());
      }
    }
    return nombres.join(' + ');
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final anchoPantalla = MediaQuery.of(context).size.width;
    final esEscritorio = anchoPantalla >= 900;
    final esMovil = anchoPantalla < 768;

    if (_cargando) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: CircularProgressIndicator(color: tema.primary),
        ),
      );
    }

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
          if (!kIsWeb && _modoOffline) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 14),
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
                      'Modo sin conexión · Mostrando catálogo de servicios guardado localmente.',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.amber.shade900),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // CABECERA
          if (esMovil) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(Icons.medical_services_outlined, color: tema.primary, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Servicios y Combos Médicos',
                    style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.bold, color: tema.textPrimary),
                  ),
                ),
              ],
            ),
            if (!_mostrarFormulario) ...[
              const SizedBox(height: 12),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _abrirNuevoFormulario,
                icon: const Icon(Icons.add_rounded, size: 20),
                label: const Text('Agregar Nuevo Servicio', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ] else
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 12,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.medical_services_outlined, color: tema.primary, size: 24),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        'Servicios y Combos Médicos',
                        style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: tema.textPrimary),
                      ),
                    ),
                  ],
                ),
                if (!_mostrarFormulario)
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tema.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: _abrirNuevoFormulario,
                    icon: const Icon(Icons.add_rounded, size: 20),
                    label: const Text('Agregar Nuevo Servicio', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
              ],
            ),
          const SizedBox(height: 20),

          // FORMULARIO DESPLEGABLE (CREAR / EDITAR)
          if (_mostrarFormulario) ...[
            _construirFormulario(tema, esEscritorio),
            const SizedBox(height: 24),
          ],

          // LISTADO (TABLA EN ESCRITORIO / TARJETAS EN MÓVIL)
          if (_items.isEmpty)
            Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                color: tema.background,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: tema.borderSoft),
              ),
              child: Text(
                'No has creado servicios o combos todavía. Pulsa "+ Agregar Nuevo Servicio" para comenzar.',
                textAlign: TextAlign.center,
                style: TextStyle(color: tema.textSecondary, fontStyle: FontStyle.italic),
              ),
            )
          else if (esEscritorio)
            _construirTablaEscritorio(tema)
          else
            _construirTarjetasMovil(tema),
        ],
      ),
    );
  }

  Widget _construirFormulario(AppThemeController tema, bool esEscritorio) {
    final tituloForm = _editandoId != null
        ? 'Editar Servicio o Combo Médico'
        : 'Crear Nuevo Servicio o Combo Dinámico';

    final precioActual = double.tryParse(_precioCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;
    final cuotasActuales = int.tryParse(_cuotasCtrl.text.trim()) ?? 1;
    final cuotaEstimada = cuotasActuales > 0 ? (precioActual / cuotasActuales) : precioActual;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.primary.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tituloForm, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: tema.primaryDark)),
          const Divider(height: 22),

          if (esEscritorio)
            Row(
              children: [
                Expanded(child: _dropdownTipo(tema)),
                const SizedBox(width: 14),
                Expanded(child: _campoNombre(tema)),
              ],
            )
          else ...[
            _dropdownTipo(tema),
            const SizedBox(height: 12),
            _campoNombre(tema),
          ],
          const SizedBox(height: 12),

          TextField(
            controller: _descripcionCtrl,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: 'Descripción',
              hintText: 'Detalle lo que incluye...',
              filled: true,
              fillColor: tema.surface,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),

          // CHECKBOXES DE SERVICIOS INCLUIDOS SI ES COMBO
          if (_tipoSeleccionado == 'combo') ...[
            const SizedBox(height: 14),
            Text(
              'Servicios que incluye el Combo *',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: tema.textPrimary),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: tema.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: tema.borderSoft),
              ),
              child: _serviciosIndividuales.isEmpty
                  ? Text(
                      'Aviso: Debe crear primero al menos un Servicio Individual antes de armar un combo.',
                      style: TextStyle(color: Colors.red.shade700, fontSize: 13),
                    )
                  : Column(
                      children: _serviciosIndividuales.map((srv) {
                        final idSrv = int.tryParse(srv['id'].toString()) ?? 0;
                        final precioSrv = double.tryParse((srv['precio'] ?? '0').toString()) ?? 0.0;
                        final marcado = _comboServiciosIds.contains(idSrv);

                        return CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          activeColor: tema.primary,
                          value: marcado,
                          title: Text(
                            '${srv['nombre_servicio']} (Valuado en: \$${precioSrv.toStringAsFixed(2)})',
                            style: const TextStyle(fontSize: 13),
                          ),
                          onChanged: (val) {
                            setState(() {
                              if (val == true) {
                                _comboServiciosIds.add(idSrv);
                              } else {
                                _comboServiciosIds.remove(idSrv);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
            ),
          ],

          const SizedBox(height: 14),
          Wrap(
            spacing: 14,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: esEscritorio ? 260 : double.infinity,
                child: TextField(
                  controller: _precioCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Precio Global (\$ USD) *',
                    prefixText: '\$ ',
                    filled: true,
                    fillColor: tema.surface,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: tema.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: tema.borderSoft),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Checkbox(
                      value: _permiteFinanciamiento,
                      activeColor: tema.primary,
                      onChanged: (v) {
                        setState(() {
                          _permiteFinanciamiento = v == true;
                          if (_permiteFinanciamiento && (int.tryParse(_cuotasCtrl.text.trim()) ?? 0) < 2) {
                            _cuotasCtrl.text = '3';
                          }
                        });
                      },
                    ),
                    Flexible(
                      child: Text(
                        'Puede ser Financiado (Semanal)',
                        style: TextStyle(fontWeight: FontWeight.w600, color: tema.textPrimary, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          if (_permiteFinanciamiento) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: tema.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: tema.primary.withValues(alpha: 0.35)),
              ),
              child: Wrap(
                spacing: 14,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: esEscritorio ? 210 : double.infinity,
                    child: TextField(
                      controller: _cuotasCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Cantidad de Cuotas *',
                        hintText: 'Ej: 3',
                        filled: true,
                        fillColor: tema.background,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: tema.primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Frecuencia: Semanal • Cuota aprox.: \$${cuotaEstimada.toStringAsFixed(2)}',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: tema.primaryDark),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 18),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _guardando ? null : _guardarServicio,
                icon: _guardando
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Icon(Icons.save_outlined, size: 18),
                label: Text(
                  _guardando
                      ? 'Guardando...'
                      : (_editandoId != null ? 'Actualizar Registro' : 'Guardar Servicio o Combo'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _cancelarFormulario,
                child: const Text('Cancelar'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _dropdownTipo(AppThemeController tema) {
    return DropdownButtonFormField<String>(
      key: ValueKey('tipo-$_tipoSeleccionado'),
      initialValue: _tipoSeleccionado,
      decoration: InputDecoration(
        labelText: 'Tipo de Registro *',
        filled: true,
        fillColor: tema.surface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      ),
      items: const [
        DropdownMenuItem(value: 'servicio', child: Text('Servicio Individual')),
        DropdownMenuItem(value: 'combo', child: Text('Combo Médico (Múltiples Servicios)')),
      ],
      onChanged: (v) => setState(() => _tipoSeleccionado = v ?? 'servicio'),
    );
  }

  Widget _campoNombre(AppThemeController tema) {
    return TextField(
      controller: _nombreCtrl,
      decoration: InputDecoration(
        labelText: 'Nombre del Servicio / Combo *',
        hintText: 'Ej: Consulta + Eco Abdominal',
        filled: true,
        fillColor: tema.surface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  Widget _badgeFinanciamiento(Map item, double precio) {
    final permiteFin = _itemPermiteFinanciamiento(item);
    if (!permiteFin) {
      return Text(
        'Solo contado',
        style: TextStyle(fontSize: 11, color: Colors.grey.shade600, fontWeight: FontWeight.w500),
      );
    }
    final cuotas = _itemCantidadCuotas(item);
    final freq = (item['frecuencia_cuotas'] ?? 'semanal').toString();
    final cuotaVal = cuotas > 0 ? (precio / cuotas) : precio;

    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.amber.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.amber.shade300),
      ),
      child: Text(
        'Financiado: $cuotas cuotas ($freq) • \$${cuotaVal.toStringAsFixed(2)} c/u',
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
      ),
    );
  }

  // =========================================================================
  // VISTA ESCRITORIO: TABLA CON COLUMNAS ALINEADAS AL PLUGIN ORIGINAL
  // =========================================================================
  Widget _construirTablaEscritorio(AppThemeController tema) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tema.borderSoft),
      ),
      clipBehavior: Clip.antiAlias,
      child: Table(
        columnWidths: const {
          0: FlexColumnWidth(2.2),
          1: FlexColumnWidth(1.2),
          2: FlexColumnWidth(3.2),
          3: FlexColumnWidth(1.6),
          4: FlexColumnWidth(1.0),
          5: FlexColumnWidth(1.2),
        },
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            decoration: BoxDecoration(color: tema.background),
            children: const [
              Padding(padding: EdgeInsets.all(14), child: Text('Nombre', style: TextStyle(fontWeight: FontWeight.bold))),
              Padding(padding: EdgeInsets.all(14), child: Text('Tipo', style: TextStyle(fontWeight: FontWeight.bold))),
              Padding(padding: EdgeInsets.all(14), child: Text('Detalle / Servicios Incluidos', style: TextStyle(fontWeight: FontWeight.bold))),
              Padding(padding: EdgeInsets.all(14), child: Text('Precio / Cuotas', style: TextStyle(fontWeight: FontWeight.bold))),
              Padding(padding: EdgeInsets.all(14), child: Text('Estatus', style: TextStyle(fontWeight: FontWeight.bold))),
              Padding(padding: EdgeInsets.all(14), child: Text('Acciones', style: TextStyle(fontWeight: FontWeight.bold))),
            ],
          ),
          ..._items.map((raw) {
            final item = Map<String, dynamic>.from(raw as Map);
            final esCombo = (item['tipo'] ?? 'servicio').toString() == 'combo';
            final esActivo = (item['estado'] ?? 'activo').toString() == 'activo';
            final esPendienteSync = item['pendiente_sync'] == 1 || item['pendiente_sync'] == true;
            final precio = double.tryParse((item['precio'] ?? '0').toString()) ?? 0.0;
            final detalle = esCombo
                ? 'Incluye: ${_obtenerDetalleCombo(item)}'
                : (item['descripcion'] ?? '').toString();

            return TableRow(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: tema.borderSoft)),
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          (item['nombre_servicio'] ?? '').toString(),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (esPendienteSync) ...[
                        const SizedBox(width: 6),
                        Tooltip(
                          message: 'Pendiente por sincronizar',
                          child: Icon(Icons.cloud_upload_outlined, size: 15, color: Colors.amber.shade800),
                        ),
                      ],
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: esCombo ? Colors.blue.shade50 : Colors.teal.shade50,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        esCombo ? 'COMBO' : 'SERVICIO',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: esCombo ? Colors.blue.shade800 : Colors.teal.shade800,
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(detalle, style: TextStyle(fontSize: 13, color: tema.textSecondary)),
                ),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('\$${precio.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                      _badgeFinanciamiento(item, precio),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Switch(
                    value: esActivo,
                    activeThumbColor: tema.primary,
                    onChanged: (v) => _cambiarEstado(raw, v),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Editar',
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.lightBlue.shade600,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        onPressed: () => _editarItem(item),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: 'Eliminar',
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.red.shade500,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        icon: const Icon(Icons.delete_outline, size: 18),
                        onPressed: () => _confirmarEliminar(item),
                      ),
                    ],
                  ),
                ),
              ],
            );
          }),
        ],
      ),
    );
  }

  // =========================================================================
  // VISTA MÓVIL: CARD VIEW RESPONSIVO
  // =========================================================================
  Widget _construirTarjetasMovil(AppThemeController tema) {
    return Column(
      children: _items.map((raw) {
        final item = Map<String, dynamic>.from(raw as Map);
        final esCombo = (item['tipo'] ?? 'servicio').toString() == 'combo';
        final esActivo = (item['estado'] ?? 'activo').toString() == 'activo';
        final esPendienteSync = item['pendiente_sync'] == 1 || item['pendiente_sync'] == true;
        final precio = double.tryParse((item['precio'] ?? '0').toString()) ?? 0.0;
        final detalle = esCombo
            ? 'Incluye: ${_obtenerDetalleCombo(item)}'
            : (item['descripcion'] ?? '').toString();

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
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
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            (item['nombre_servicio'] ?? '').toString(),
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                        ),
                        if (esPendienteSync) ...[
                          const SizedBox(width: 6),
                          Icon(Icons.cloud_upload_outlined, size: 16, color: Colors.amber.shade800),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: esCombo ? Colors.blue.shade50 : Colors.teal.shade50,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      esCombo ? 'COMBO' : 'SERVICIO',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: esCombo ? Colors.blue.shade800 : Colors.teal.shade800,
                      ),
                    ),
                  ),
                ],
              ),
              if (detalle.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(detalle, style: TextStyle(fontSize: 13, color: tema.textSecondary)),
              ],
              const SizedBox(height: 6),
              _badgeFinanciamiento(item, precio),
              const Divider(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('\$${precio.toStringAsFixed(2)}', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: tema.primaryDark)),
                  Row(
                    children: [
                      Switch(
                        value: esActivo,
                        activeThumbColor: tema.primary,
                        onChanged: (v) => _cambiarEstado(raw, v),
                      ),
                      IconButton(
                        icon: Icon(Icons.edit_outlined, color: Colors.lightBlue.shade700),
                        onPressed: () => _editarItem(item),
                      ),
                      IconButton(
                        icon: Icon(Icons.delete_outline, color: Colors.red.shade600),
                        onPressed: () => _confirmarEliminar(item),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}
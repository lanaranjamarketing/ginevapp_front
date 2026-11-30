import 'package:flutter/material.dart';
import '../../core/api_service.dart';
import '../../core/theme_service.dart';

class PlanesMasterTab extends StatefulWidget {
  final Map<dynamic, dynamic> usuario;

  const PlanesMasterTab({super.key, required this.usuario});

  @override
  State<PlanesMasterTab> createState() => _PlanesMasterTabState();
}

class _PlanesMasterTabState extends State<PlanesMasterTab> {
  int _subTab = 0; // 0: Catálogo de Planes, 1: Suscripciones de Usuarios
  bool _cargandoPlanes = true;
  bool _cargandoSuscripciones = true;

  List<dynamic> _planes = [];
  List<dynamic> _suscripciones = [];
  List<dynamic> _usuariosElegibles = [];

  String _filtroEstadoSusc = 'todos';
  final TextEditingController _buscadorSuscCtrl = TextEditingController();

  Map<dynamic, dynamic> get _usuarioActual => widget.usuario;

  int get _masterId {
    final uid = int.tryParse((_usuarioActual['user_id'] ?? '0').toString()) ?? 0;
    if (uid > 0) return uid;
    return int.tryParse((_usuarioActual['id'] ?? '0').toString()) ?? 0;
  }

  @override
  void initState() {
    super.initState();
    _cargarTodo();
  }

  @override
  void dispose() {
    _buscadorSuscCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarTodo() async {
    await Future.wait([
      _cargarPlanes(),
      _cargarSuscripciones(),
      _cargarUsuariosElegibles(),
    ]);
  }

  Future<void> _cargarPlanes() async {
    if (!mounted) return;
    setState(() => _cargandoPlanes = true);
    try {
      final res = await ApiService.obtenerPlanesMaster(_masterId);
      if (!mounted) return;
      if (res is Map && res['status'] == 'success') {
        final lista = res['planes'] ?? res['data'] ?? [];
        setState(() {
          _planes = lista is List ? lista : [];
          _cargandoPlanes = false;
        });
      } else if (res is List) {
        setState(() {
          _planes = res;
          _cargandoPlanes = false;
        });
      } else {
        setState(() => _cargandoPlanes = false);
      }
    } catch (_) {
      if (mounted) setState(() => _cargandoPlanes = false);
    }
  }

  Future<void> _cargarSuscripciones() async {
    if (!mounted) return;
    setState(() => _cargandoSuscripciones = true);
    try {
      final res = await ApiService.obtenerSuscripcionesMaster(_masterId);
      if (!mounted) return;
      if (res is Map && res['status'] == 'success') {
        final lista = res['suscripciones'] ?? res['data'] ?? [];
        setState(() {
          _suscripciones = lista is List ? lista : [];
          _cargandoSuscripciones = false;
        });
      } else if (res is List) {
        setState(() {
          _suscripciones = res;
          _cargandoSuscripciones = false;
        });
      } else {
        setState(() => _cargandoSuscripciones = false);
      }
    } catch (_) {
      if (mounted) setState(() => _cargandoSuscripciones = false);
    }
  }

  Future<void> _cargarUsuariosElegibles() async {
    try {
      final resMed = await ApiService.obtenerUsuariosMaster(
        masterId: _masterId,
        rol: 'medico',
      );
      final resLab = await ApiService.obtenerUsuariosMaster(
        masterId: _masterId,
        rol: 'gm_laboratorio',
      );
      final List<dynamic> combinados = [];

      if (resMed is Map && resMed['usuarios'] is List) {
        combinados.addAll(resMed['usuarios'] as List);
      } else if (resMed is Map && resMed['data'] is List) {
        combinados.addAll(resMed['data'] as List);
      }

      if (resLab is Map && resLab['usuarios'] is List) {
        combinados.addAll(resLab['usuarios'] as List);
      } else if (resLab is Map && resLab['data'] is List) {
        combinados.addAll(resLab['data'] as List);
      }

      if (mounted) {
        setState(() => _usuariosElegibles = combinados);
      }
    } catch (_) {}
  }

  void _mostrarSnack(String msg, {bool esError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: esError ? Colors.red.shade700 : Colors.green.shade700,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // =========================================================================
  // MODAL: CREAR / EDITAR PLAN
  // =========================================================================
  Future<void> _abrirModalPlan({Map<dynamic, dynamic>? planExistente}) async {
    final esEdicion = planExistente != null;
    final nombreCtrl = TextEditingController(text: (planExistente?['nombre'] ?? '').toString());
    final descCtrl = TextEditingController(text: (planExistente?['descripcion'] ?? '').toString());
    final precioCtrl = TextEditingController(text: (planExistente?['precio_usd'] ?? '25.00').toString());
    final duracionCtrl = TextEditingController(text: (planExistente?['duracion_dias'] ?? '30').toString());
    final diasTrialCtrl = TextEditingController(text: (planExistente?['dias_trial'] ?? '30').toString());
    final limCitasCtrl = TextEditingController(text: (planExistente?['limite_citas'] ?? '0').toString());
    final limAsistCtrl = TextEditingController(text: (planExistente?['limite_asistentes'] ?? '2').toString());
    final caractCtrl = TextEditingController(
      text: (planExistente?['caracteristicas_texto'] ?? planExistente?['caracteristicas'] ?? '').toString(),
    );

    String estadoPlan = (planExistente?['estado'] ?? 'activo').toString();
    bool guardandoModal = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        final tema = AppThemeController.instance;
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  Icon(Icons.workspace_premium_rounded, color: tema.primary),
                  const SizedBox(width: 8),
                  Text(
                    esEdicion ? 'Editar Plan de Suscripción' : 'Nuevo Plan de Suscripción',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              content: SizedBox(
                width: 480,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: nombreCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Nombre del Plan * (Ej. Plan Básico)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: descCtrl,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Descripción corta',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: precioCtrl,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: const InputDecoration(
                                labelText: 'Precio (USD) *',
                                prefixText: '\$ ',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: duracionCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Duración (Días) *',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: diasTrialCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Días Prueba Gratis',
                                border: OutlineInputBorder(),
                                isDense: true,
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
                              controller: limCitasCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Límite Citas/Mes (0 = Ilimitado)',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: limAsistCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Máx. Asistentes',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: caractCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Beneficios incluidos (separados por coma)',
                          hintText: 'Agenda ilimitada, BioLink público, Historias clínicas PDF, Soporte WhatsApp',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: estadoPlan == 'inactivo' ? 'inactivo' : 'activo',
                        decoration: const InputDecoration(
                          labelText: 'Estado del Plan',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: const [
                          DropdownMenuItem(value: 'activo', child: Text('Activo (Visible para suscripción)')),
                          DropdownMenuItem(value: 'inactivo', child: Text('Inactivo / Pausado')),
                        ],
                        onChanged: (val) {
                          if (val != null) setModalState(() => estadoPlan = val);
                        },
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
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tema.primary,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: guardandoModal
                      ? null
                      : () async {
                          final nombre = nombreCtrl.text.trim();
                          final precio = double.tryParse(precioCtrl.text.trim().replaceAll(',', '.')) ?? -1;
                          final duracion = int.tryParse(duracionCtrl.text.trim()) ?? 30;
                          final diasTrial = int.tryParse(diasTrialCtrl.text.trim()) ?? 0;

                          if (nombre.isEmpty || precio < 0 || duracion <= 0) {
                            _mostrarSnack('Complete nombre, precio válido y duración en días.', esError: true);
                            return;
                          }

                          setModalState(() => guardandoModal = true);

                          final payload = <String, dynamic>{
                            'master_id': _masterId,
                            if (esEdicion) 'id': planExistente['id'],
                            'nombre': nombre,
                            'descripcion': descCtrl.text.trim(),
                            'precio_usd': precio,
                            'duracion_dias': duracion,
                            'dias_trial': diasTrial,
                            'limite_citas': int.tryParse(limCitasCtrl.text.trim()) ?? 0,
                            'limite_asistentes': int.tryParse(limAsistCtrl.text.trim()) ?? 1,
                            'caracteristicas': caractCtrl.text.trim(),
                            'estado': estadoPlan,
                          };

                          final res = await ApiService.guardarPlanMaster(_masterId, payload);
                          if (!mounted) return;
                          setModalState(() => guardandoModal = false);

                          if (res is Map && res['status'] == 'success') {
                            if (ctx.mounted) Navigator.pop(ctx);
                            _mostrarSnack((res['mensaje'] ?? 'Plan guardado correctamente.').toString());
                            _cargarPlanes();
                          } else {
                            _mostrarSnack(
                              (res is Map ? (res['mensaje'] ?? 'No se pudo guardar el plan.') : 'Error de red')
                                  .toString(),
                              esError: true,
                            );
                          }
                        },
                  icon: const Icon(Icons.save_rounded, size: 18),
                  label: Text(guardandoModal ? 'Guardando...' : 'Guardar Plan'),
                ),
              ],
            );
          },
        );
      },
    );

    nombreCtrl.dispose();
    descCtrl.dispose();
    precioCtrl.dispose();
    duracionCtrl.dispose();
    diasTrialCtrl.dispose();
    limCitasCtrl.dispose();
    limAsistCtrl.dispose();
    caractCtrl.dispose();
  }

  // =========================================================================
  // MODAL: ASIGNAR O RENOVAR SUSCRIPCIÓN MANUAL A UN MÉDICO / LABORATORIO
  // =========================================================================
  Future<void> _abrirModalAsignarSuscripcion({Map<dynamic, dynamic>? suscripcionPrevia}) async {
    int usuarioSeleccionadoId = int.tryParse(
          (suscripcionPrevia?['medico_id'] ?? suscripcionPrevia?['usuario_id'] ?? '0').toString(),
        ) ??
        0;

    if (usuarioSeleccionadoId == 0 && _usuariosElegibles.isNotEmpty) {
      final u0 = _usuariosElegibles.first as Map;
      usuarioSeleccionadoId = int.tryParse((u0['user_id'] ?? u0['id'] ?? '0').toString()) ?? 0;
    }

    int planSeleccionadoId = int.tryParse((suscripcionPrevia?['plan_id'] ?? '0').toString()) ?? 0;
    if (planSeleccionadoId == 0 && _planes.isNotEmpty) {
      final p0 = _planes.first as Map;
      planSeleccionadoId = int.tryParse((p0['id'] ?? '0').toString()) ?? 0;
    }

    Map<dynamic, dynamic>? planActualObj() {
      for (final p in _planes) {
        final pm = p as Map;
        if ((int.tryParse((pm['id'] ?? '0').toString()) ?? 0) == planSeleccionadoId) {
          return pm;
        }
      }
      return _planes.isNotEmpty ? _planes.first as Map : null;
    }

    final planInicial = planActualObj();
    final montoCtrl = TextEditingController(
      text: (suscripcionPrevia?['precio_usd'] ?? planInicial?['precio_usd'] ?? '25.00').toString(),
    );
    final diasCtrl = TextEditingController(
      text: (planInicial?['duracion_dias'] ?? '30').toString(),
    );
    final refCtrl = TextEditingController(text: (suscripcionPrevia?['referencia_pago'] ?? '').toString());

    String metodoPago = 'pago_movil';
    String estadoSusc = 'activa';
    bool esTrial = false;
    bool guardandoSusc = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        final tema = AppThemeController.instance;
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  Icon(Icons.verified_user_rounded, color: tema.primary),
                  const SizedBox(width: 8),
                  const Text(
                    'Asignar / Renovar Suscripción',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              content: SizedBox(
                width: 480,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_usuariosElegibles.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.amber.shade300),
                          ),
                          child: const Text(
                            'No hay médicos o laboratorios cargados. Registre primero un especialista.',
                            style: TextStyle(fontSize: 12),
                          ),
                        )
                      else
                        DropdownButtonFormField<int>(
                          initialValue: usuarioSeleccionadoId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Médico o Laboratorio *',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: _usuariosElegibles.map((uRaw) {
                            final u = uRaw as Map;
                            final id = int.tryParse((u['user_id'] ?? u['id'] ?? '0').toString()) ?? 0;
                            final nombre = '${u['nombre'] ?? ''} ${u['apellido'] ?? ''}'.trim();
                            final ced = (u['cedula'] ?? '').toString();
                            final rol = (u['rol_medico'] ?? u['rol'] ?? '').toString();
                            return DropdownMenuItem<int>(
                              value: id,
                              child: Text(
                                '$nombre ($ced) • $rol',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13),
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) setModalState(() => usuarioSeleccionadoId = val);
                          },
                        ),
                      const SizedBox(height: 12),
                      if (_planes.isNotEmpty)
                        DropdownButtonFormField<int>(
                          initialValue: planSeleccionadoId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Plan a Asignar *',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: _planes.map((pRaw) {
                            final p = pRaw as Map;
                            final id = int.tryParse((p['id'] ?? '0').toString()) ?? 0;
                            final nom = (p['nombre'] ?? 'Plan').toString();
                            final pr = (p['precio_usd'] ?? '0').toString();
                            final dias = (p['duracion_dias'] ?? '30').toString();
                            return DropdownMenuItem<int>(
                              value: id,
                              child: Text('$nom — \$$pr USD ($dias días)', style: const TextStyle(fontSize: 13)),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setModalState(() {
                                planSeleccionadoId = val;
                                final pSel = planActualObj();
                                if (pSel != null) {
                                  montoCtrl.text = (pSel['precio_usd'] ?? '25.00').toString();
                                  diasCtrl.text = (pSel['duracion_dias'] ?? '30').toString();
                                }
                              });
                            }
                          },
                        ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: montoCtrl,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: const InputDecoration(
                                labelText: 'Monto Cobrado (USD)',
                                prefixText: '\$ ',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: diasCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Días de Vigencia',
                                border: OutlineInputBorder(),
                                isDense: true,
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
                              initialValue: metodoPago,
                              decoration: const InputDecoration(
                                labelText: 'Método de Pago',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                              items: const [
                                DropdownMenuItem(value: 'pago_movil', child: Text('Pago Móvil')),
                                DropdownMenuItem(value: 'transferencia', child: Text('Transferencia')),
                                DropdownMenuItem(value: 'zelle', child: Text('Zelle')),
                                DropdownMenuItem(value: 'efectivo_usd', child: Text('Efectivo USD')),
                                DropdownMenuItem(value: 'prueba_gratuita', child: Text('Cortesía / Trial')),
                              ],
                              onChanged: (val) {
                                if (val != null) setModalState(() => metodoPago = val);
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: estadoSusc,
                              decoration: const InputDecoration(
                                labelText: 'Estatus',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                              items: const [
                                DropdownMenuItem(value: 'activa', child: Text('Activa (Pagada)')),
                                DropdownMenuItem(value: 'trial_activo', child: Text('Prueba Gratuita')),
                                DropdownMenuItem(value: 'suspendida', child: Text('Suspendida')),
                              ],
                              onChanged: (val) {
                                if (val != null) {
                                  setModalState(() {
                                    estadoSusc = val;
                                    esTrial = estadoSusc == 'trial_activo';
                                  });
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: refCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Referencia / Comprobante de Pago',
                          hintText: 'Ej. Ref #849201 o Cortesía de lanzamiento',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: guardandoSusc ? null : () => Navigator.pop(ctx),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tema.primary,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: guardandoSusc || usuarioSeleccionadoId <= 0
                      ? null
                      : () async {
                          setModalState(() => guardandoSusc = true);
                          final pObj = planActualObj();

                          final payload = <String, dynamic>{
                            'master_id': _masterId,
                            'usuario_id': usuarioSeleccionadoId,
                            'medico_id': usuarioSeleccionadoId,
                            'plan_id': planSeleccionadoId,
                            'plan_nombre': (pObj?['nombre'] ?? 'Plan Básico').toString(),
                            'precio_usd': double.tryParse(montoCtrl.text.trim().replaceAll(',', '.')) ?? 25.0,
                            'duracion_dias': int.tryParse(diasCtrl.text.trim()) ?? 30,
                            'es_trial': esTrial ? 1 : 0,
                            'estado': estadoSusc,
                            'metodo_pago': metodoPago,
                            'referencia_pago': refCtrl.text.trim(),
                          };

                          final res = await ApiService.asignarSuscripcionMaster(_masterId, payload);
                          if (!mounted) return;
                          setModalState(() => guardandoSusc = false);

                          if (res is Map && res['status'] == 'success') {
                            if (ctx.mounted) Navigator.pop(ctx);
                            _mostrarSnack((res['mensaje'] ?? 'Suscripción activada exitosamente.').toString());
                            _cargarSuscripciones();
                          } else {
                            _mostrarSnack(
                              (res is Map ? (res['mensaje'] ?? 'Error al asignar suscripción.') : 'Error de red')
                                  .toString(),
                              esError: true,
                            );
                          }
                        },
                  icon: const Icon(Icons.check_circle_rounded, size: 18),
                  label: Text(guardandoSusc ? 'Procesando...' : 'Activar Suscripción'),
                ),
              ],
            );
          },
        );
      },
    );

    montoCtrl.dispose();
    diasCtrl.dispose();
    refCtrl.dispose();
  }

  // =========================================================================
  // UI PRINCIPAL
  // =========================================================================
  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // CABECERA CON SELECTOR DE SUB-PESTAÑAS Y BOTÓN PRINCIPAL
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
            spacing: 16,
            runSpacing: 12,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.workspace_premium_rounded, color: tema.primary, size: 22),
                      const SizedBox(width: 8),
                      Text(
                        'Planes Comerciales y Control de Suscripciones',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: tema.textPrimary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Administra los paquetes de suscripción (ej. Plan Básico \$25 / 30 días + Trial) y la vigencia de cada especialista.',
                    style: TextStyle(fontSize: 13, color: tema.textSecondary),
                  ),
                ],
              ),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: tema.textPrimary,
                      side: BorderSide(color: tema.borderSoft),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                    onPressed: _cargarTodo,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Actualizar'),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tema.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () {
                      if (_subTab == 0) {
                        _abrirModalPlan();
                      } else {
                        _abrirModalAsignarSuscripcion();
                      }
                    },
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(_subTab == 0 ? 'Crear Nuevo Plan' : 'Asignar / Renovar Suscripción'),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // BARRA DE SUB-PESTAÑAS
        Row(
          children: [
            _botonSubTab(
              tema: tema,
              indice: 0,
              icono: Icons.layers_outlined,
              titulo: 'Catálogo de Planes (${_planes.length})',
            ),
            const SizedBox(width: 10),
            _botonSubTab(
              tema: tema,
              indice: 1,
              icono: Icons.card_membership_rounded,
              titulo: 'Suscripciones Activas (${_suscripciones.length})',
            ),
          ],
        ),

        const SizedBox(height: 16),

        // CONTENIDO SEGÚN SUB-PESTAÑA
        if (_subTab == 0) _construirVistaPlanes(tema) else _construirVistaSuscripciones(tema),
      ],
    );
  }

  Widget _botonSubTab({
    required AppThemeController tema,
    required int indice,
    required IconData icono,
    required String titulo,
  }) {
    final activo = _subTab == indice;
    return InkWell(
      onTap: () => setState(() => _subTab = indice),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        decoration: BoxDecoration(
          color: activo ? tema.primary : tema.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: activo ? tema.primary : tema.borderSoft),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icono, size: 18, color: activo ? Colors.white : tema.textSecondary),
            const SizedBox(width: 8),
            Text(
              titulo,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: activo ? Colors.white : tema.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // SUB-VISTA 1: CATÁLOGO DE PLANES
  // =========================================================================
  Widget _construirVistaPlanes(AppThemeController tema) {
    if (_cargandoPlanes) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 60),
        decoration: BoxDecoration(
          color: tema.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: tema.borderSoft),
        ),
        child: Center(child: CircularProgressIndicator(color: tema.primary)),
      );
    }

    if (_planes.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(40),
        decoration: BoxDecoration(
          color: tema.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: tema.borderSoft),
        ),
        child: Column(
          children: [
            Icon(Icons.workspace_premium_outlined, size: 48, color: tema.textSecondary),
            const SizedBox(height: 12),
            Text(
              'Aún no hay planes registrados en el catálogo',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: tema.textPrimary),
            ),
            const SizedBox(height: 6),
            Text(
              'Crea tu primer paquete (ej. Plan Básico — \$25 USD / 30 días con 30 días de prueba gratis).',
              style: TextStyle(fontSize: 13, color: tema.textSecondary),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: tema.primary, foregroundColor: Colors.white),
              onPressed: () => _abrirModalPlan(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Crear Primer Plan'),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 1000 ? 3 : (constraints.maxWidth >= 650 ? 2 : 1);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
            mainAxisExtent: 270,
          ),
          itemCount: _planes.length,
          itemBuilder: (_, idx) {
            final plan = _planes[idx] as Map;
            final nombre = (plan['nombre'] ?? 'Plan').toString();
            final desc = (plan['descripcion'] ?? 'Suscripción mensual para especialistas').toString();
            final precio = (plan['precio_usd'] ?? '25.00').toString();
            final duracion = (plan['duracion_dias'] ?? '30').toString();
            final diasTrial = int.tryParse((plan['dias_trial'] ?? '0').toString()) ?? 0;
            final estado = (plan['estado'] ?? 'activo').toString().toLowerCase();
            final esActivo = estado == 'activo';

            return Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: tema.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: esActivo ? tema.primary.withValues(alpha: 0.45) : tema.borderSoft,
                  width: esActivo ? 1.5 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          nombre,
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: tema.textPrimary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: esActivo ? Colors.green.shade50 : Colors.grey.shade200,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          esActivo ? 'Activo' : 'Inactivo',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: esActivo ? Colors.green.shade800 : Colors.grey.shade700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        '\$$precio',
                        style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: tema.primary),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'USD / $duracion días',
                        style: TextStyle(fontSize: 13, color: tema.textSecondary, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  if (diasTrial > 0) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: tema.secondary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Incluye $diasTrial días de prueba gratuita',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: tema.primary),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Expanded(
                    child: Text(
                      desc,
                      style: TextStyle(fontSize: 12, color: tema.textSecondary),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Divider(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: tema.primary,
                          side: BorderSide(color: tema.borderSoft),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        ),
                        onPressed: () => _abrirModalPlan(planExistente: plan),
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        label: const Text('Editar Plan', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // =========================================================================
  // SUB-VISTA 2: SUSCRIPCIONES ACTIVAS / VIGENCIAS
  // =========================================================================
  Widget _construirVistaSuscripciones(AppThemeController tema) {
    if (_cargandoSuscripciones) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 60),
        decoration: BoxDecoration(
          color: tema.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: tema.borderSoft),
        ),
        child: Center(child: CircularProgressIndicator(color: tema.primary)),
      );
    }

    final query = _buscadorSuscCtrl.text.trim().toLowerCase();
    final filtradas = _suscripciones.where((itemRaw) {
      final s = itemRaw as Map;
      final est = (s['estado'] ?? '').toString().toLowerCase();
      if (_filtroEstadoSusc != 'todos' && est != _filtroEstadoSusc) {
        return false;
      }
      if (query.isNotEmpty) {
        final nombre = '${s['nombre'] ?? ''} ${s['apellido'] ?? ''} ${s['usuario_nombre'] ?? ''}'.toLowerCase();
        final ced = (s['cedula'] ?? '').toString().toLowerCase();
        final plan = (s['plan_nombre'] ?? '').toString().toLowerCase();
        return nombre.contains(query) || ced.contains(query) || plan.contains(query);
      }
      return true;
    }).toList();

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Barra de búsqueda y filtro por estatus
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            children: [
              SizedBox(
                width: 300,
                child: TextField(
                  controller: _buscadorSuscCtrl,
                  decoration: InputDecoration(
                    hintText: 'Buscar por médico, cédula o plan...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              SizedBox(
                width: 220,
                child: DropdownButtonFormField<String>(
                  initialValue: _filtroEstadoSusc,
                  isDense: true,
                  decoration: InputDecoration(
                    labelText: 'Filtrar por Estatus',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'todos', child: Text('Todos los estados')),
                    DropdownMenuItem(value: 'activa', child: Text('Activa (Pagada)')),
                    DropdownMenuItem(value: 'trial_activo', child: Text('Prueba Gratuita')),
                    DropdownMenuItem(value: 'vencida', child: Text('Vencida')),
                    DropdownMenuItem(value: 'suspendida', child: Text('Suspendida')),
                  ],
                  onChanged: (val) {
                    if (val != null) setState(() => _filtroEstadoSusc = val);
                  },
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          if (filtradas.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 36),
              child: Center(
                child: Text(
                  'No se encontraron suscripciones con los filtros actuales.',
                  style: TextStyle(color: tema.textSecondary, fontSize: 13),
                ),
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowColor: WidgetStateProperty.all(tema.background),
                columns: const [
                  DataColumn(label: Text('Especialista / Centro', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Plan', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Monto USD', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Inicio', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Vencimiento', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Método / Ref.', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Estatus', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Acciones', style: TextStyle(fontWeight: FontWeight.bold))),
                ],
                rows: filtradas.map((sRaw) {
                  final s = sRaw as Map;
                  final nombre = '${s['nombre'] ?? s['usuario_nombre'] ?? ''} ${s['apellido'] ?? ''}'.trim();
                  final ced = (s['cedula'] ?? '').toString();
                  final plan = (s['plan_nombre'] ?? 'Plan Básico').toString();
                  final monto = (s['precio_usd'] ?? s['monto_usd'] ?? '25.00').toString();
                  final fIni = (s['fecha_inicio'] ?? '-').toString();
                  final fFin = (s['fecha_vencimiento'] ?? s['fecha_fin'] ?? '-').toString();
                  final metodo = (s['metodo_pago'] ?? '-').toString();
                  final ref = (s['referencia_pago'] ?? '').toString();
                  final est = (s['estado'] ?? 'activa').toString().toLowerCase();

                  Color badgeBg = Colors.green.shade50;
                  Color badgeText = Colors.green.shade800;
                  String etiqueta = est.toUpperCase();

                  if (est == 'trial_activo') {
                    badgeBg = Colors.blue.shade50;
                    badgeText = Colors.blue.shade800;
                    etiqueta = 'TRIAL GRATIS';
                  } else if (est == 'vencida' || est == 'suspendida') {
                    badgeBg = Colors.red.shade50;
                    badgeText = Colors.red.shade800;
                  }

                  return DataRow(
                    cells: [
                      DataCell(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              nombre.isEmpty ? 'Usuario #${s['medico_id'] ?? s['usuario_id']}' : nombre,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                            if (ced.isNotEmpty)
                              Text(ced, style: TextStyle(fontSize: 11, color: tema.textSecondary)),
                          ],
                        ),
                      ),
                      DataCell(Text(plan, style: const TextStyle(fontSize: 13))),
                      DataCell(Text('\$$monto', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                      DataCell(Text(fIni, style: const TextStyle(fontSize: 12))),
                      DataCell(Text(fFin, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                      DataCell(
                        Text(
                          ref.isNotEmpty ? '$metodo ($ref)' : metodo,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      DataCell(
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(12)),
                          child: Text(
                            etiqueta,
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: badgeText),
                          ),
                        ),
                      ),
                      DataCell(
                        TextButton.icon(
                          onPressed: () => _abrirModalAsignarSuscripcion(suscripcionPrevia: s),
                          icon: Icon(Icons.autorenew_rounded, size: 16, color: tema.primary),
                          label: Text('Renovar', style: TextStyle(color: tema.primary, fontSize: 12)),
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }
}
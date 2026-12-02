import 'package:flutter/material.dart';
import '../../core/api_service.dart';
import '../../core/theme_service.dart';

class ServiciosMedicoTab extends StatefulWidget {
  final Map usuario;

  const ServiciosMedicoTab({
    super.key,
    required this.usuario,
  });

  @override
  State createState() => _ServiciosMedicoTabState();
}

class _ServiciosMedicoTabState extends State {
  bool _cargando = true;
  bool _guardando = false;
  bool _mostrarFormulario = false;

  List _items = [];
  int? _editandoId;

  // Controladores de formulario
  String _tipoSeleccionado = 'servicio'; // 'servicio' | 'combo'
  final _nombreCtrl = TextEditingController();
  final _descripcionCtrl = TextEditingController();
  final _precioCtrl = TextEditingController(text: '0.00');
  bool _permiteFinanciamiento = false;
  final _cuotasCtrl = TextEditingController(text: '3');
  final String _frecuenciaCuotas = 'semanal';
  final Set _comboServiciosIds = {};

  Map get _usuarioActual => (widget as ServiciosMedicoTab).usuario;

  int get _medicoId {
    final uid = int.tryParse((_usuarioActual['user_id'] ?? '0').toString()) ?? 0;
    if (uid > 0) return uid;
    return int.tryParse((_usuarioActual['id'] ?? '0').toString()) ?? 0;
  }

  List get _serviciosIndividuales =>
      _items.where((e) => (e['tipo'] ?? 'servicio').toString() == 'servicio').toList();

  @override
  void initState() {
    super.initState();
    _cargarServicios();
  }

  @override
  void dispose() {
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

  Future _cargarServicios() async {
    setState(() => _cargando = true);
    final res = await ApiService.obtenerServiciosMedico(_medicoId);
    if (!mounted) return;

    if (res['status'] == 'success' && res['data'] is List) {
      _items = List.from(res['data']);
    }
    setState(() => _cargando = false);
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

  Future _guardarServicio() async {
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

    setState(() => _guardando = true);
    final res = await ApiService.guardarServicioMedico({
      if (_editandoId != null) 'id': _editandoId,
      'medico_id': _medicoId,
      'tipo': _tipoSeleccionado,
      'nombre_servicio': nombre,
      'descripcion': _descripcionCtrl.text.trim(),
      'precio': precioVal,
      'permite_financiamiento': _permiteFinanciamiento ? 1 : 0,
      'cantidad_cuotas': cuotasFinales,
      'frecuencia_cuotas': _frecuenciaCuotas,
      'items_combo': _tipoSeleccionado == 'combo' ? _comboServiciosIds.toList() : [],
    });
    setState(() => _guardando = false);

    if (res['status'] == 'success') {
      _notificar(res['mensaje'] ?? 'Guardado correctamente');
      _cancelarFormulario();
      await _cargarServicios();
    } else {
      _notificar(res['mensaje'] ?? 'Error al guardar registro', esError: true);
    }
  }

  Future _cambiarEstado(Map item, bool activo) async {
    final id = int.tryParse(item['id'].toString()) ?? 0;
    if (id <= 0) return;

    final nuevoEstado = activo ? 'activo' : 'inactivo';
    setState(() {
      item['estado'] = nuevoEstado;
    });

    final res = await ApiService.cambiarEstadoServicioMedico(id, _medicoId, nuevoEstado);
    if (res['status'] != 'success') {
      _notificar(res['mensaje'] ?? 'No se pudo cambiar el estatus', esError: true);
      await _cargarServicios();
    }
  }

  Future _confirmarEliminar(Map item) async {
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

    final id = int.tryParse(item['id'].toString()) ?? 0;
    final res = await ApiService.eliminarServicioMedico(id, _medicoId);
    if (res['status'] == 'success') {
      _notificar(res['mensaje'] ?? 'Registro eliminado');
      await _cargarServicios();
    } else {
      _notificar(res['mensaje'] ?? 'Error al eliminar', esError: true);
    }
  }

  String _obtenerDetalleCombo(Map item) {
    final raw = item['items_combo'];
    if (raw is! List || raw.isEmpty) return '';
    final nombres = <String>[];
    for (final idRaw in raw) {
      final idBuscado = int.tryParse(idRaw.toString());
      final encontrado = _items.firstWhere(
        (e) => int.tryParse(e['id'].toString()) == idBuscado,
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
    return DropdownButtonFormField(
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
          ..._items.map((item) {
            final esCombo = (item['tipo'] ?? 'servicio').toString() == 'combo';
            final esActivo = (item['estado'] ?? 'activo').toString() == 'activo';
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
                  child: Text((item['nombre_servicio'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.w600)),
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
                    onChanged: (v) => _cambiarEstado(item, v),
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
      children: _items.map((item) {
        final esCombo = (item['tipo'] ?? 'servicio').toString() == 'combo';
        final esActivo = (item['estado'] ?? 'activo').toString() == 'activo';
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
                    child: Text(
                      (item['nombre_servicio'] ?? '').toString(),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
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
                        onChanged: (v) => _cambiarEstado(item, v),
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
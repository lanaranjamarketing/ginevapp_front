import 'package:flutter/material.dart';
import '../../core/api_service.dart';
import '../../core/theme_service.dart';

class MedicosMasterTab extends StatefulWidget {
  final Map usuario;
  final VoidCallback? onActualizado;

  const MedicosMasterTab({
    super.key,
    required this.usuario,
    this.onActualizado,
  });

  @override
  State<MedicosMasterTab> createState() => _MedicosMasterTabState();
}

class _MedicosMasterTabState extends State<MedicosMasterTab> {
  final TextEditingController _busquedaCtrl = TextEditingController();
  String _filtroEstatus = '';
  bool _cargando = true;
  List _medicos = [];
  List _planes = [];
  List _especialidades = [];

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
    super.dispose();
  }

  Future _cargarTodo() async {
    setState(() => _cargando = true);
    final results = await Future.wait([
      ApiService.obtenerUsuariosMaster(
        masterId: _masterId,
        rol: 'gm_medico',
        q: _busquedaCtrl.text.trim(),
        estatus: _filtroEstatus,
      ),
      ApiService.obtenerPlanesMaster(_masterId),
      ApiService.obtenerCatalogos(),
    ]);

    if (!mounted) return;

    final resMed = results[0];
    final resPlanes = results[1];
    final resCat = results[2];

    List listaMed = [];
    if (resMed is Map && resMed['status'] == 'success' && resMed['usuarios'] is List) {
      listaMed = resMed['usuarios'] as List;
    }

    List listaPlanes = [];
    if (resPlanes is Map && resPlanes['status'] == 'success' && resPlanes['planes'] is List) {
      listaPlanes = (resPlanes['planes'] as List)
          .where((p) => p is Map && (p['estado'] ?? 'activo') == 'activo')
          .toList();
    }

    List listaEsp = [];
    if (resCat is Map && resCat['status'] == 'success') {
      final data = resCat['data'] is Map ? resCat['data'] : resCat;
      if (data['especialidades'] is List) {
        listaEsp = data['especialidades'] as List;
      }
    }

    setState(() {
      _medicos = listaMed;
      _planes = listaPlanes;
      _especialidades = listaEsp;
      _cargando = false;
    });
  }

  void _notificar(String mensaje, {bool esError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensaje),
        backgroundColor: esError ? Colors.red.shade700 : Colors.green.shade700,
      ),
    );
  }

  Future _cambiarEstatus(Map med, String nuevoEstatus) async {
    final id = int.tryParse((med['id'] ?? '0').toString()) ?? 0;
    if (id <= 0) return;

    final res = await ApiService.cambiarEstadoUsuarioMaster(
      masterId: _masterId,
      id: id,
      estatus: nuevoEstatus,
    );

    if (res is Map && res['status'] == 'success') {
      _notificar(res['mensaje'] ?? 'Estado actualizado.');
      await _cargarTodo();
      widget.onActualizado?.call();
    } else {
      _notificar(
        (res is Map ? res['mensaje'] : null) ?? 'No se pudo cambiar el estado.',
        esError: true,
      );
    }
  }

  Future _confirmarEliminar(Map med) async {
    final tema = AppThemeController.instance;
    final nombre = '${med['nombre'] ?? ''} ${med['apellido'] ?? ''}'.trim();
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: tema.surface,
        title: Text('Eliminar Especialista', style: TextStyle(color: tema.textPrimary, fontWeight: FontWeight.bold)),
        content: Text(
          '¿Seguro que deseas eliminar permanentemente al Dr(a). $nombre del sistema?',
          style: TextStyle(color: tema.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancelar', style: TextStyle(color: tema.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade700, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmar != true) return;
    final id = int.tryParse((med['id'] ?? '0').toString()) ?? 0;
    final res = await ApiService.eliminarUsuarioMaster(_masterId, id);

    if (res is Map && res['status'] == 'success') {
      _notificar(res['mensaje'] ?? 'Médico eliminado.');
      await _cargarTodo();
      widget.onActualizado?.call();
    } else {
      _notificar(
        (res is Map ? res['mensaje'] : null) ?? 'Error al eliminar especialista.',
        esError: true,
      );
    }
  }

  void _abrirModalMedico({Map? medico}) {
    final tema = AppThemeController.instance;
    final esEdicion = medico != null;

    String tipoId = (medico?['tipo_identificacion'] ?? 'V').toString();
    if (!['V', 'E', 'J', 'P'].contains(tipoId)) tipoId = 'V';
    String sexo = (medico?['sexo'] ?? 'Femenino').toString();
    if (!['Femenino', 'Masculino'].contains(sexo)) sexo = 'Femenino';
    String estatus = (medico?['estatus'] ?? 'activo').toString();
    if (!['activo', 'pendiente', 'suspendido', 'inactivo'].contains(estatus)) estatus = 'activo';

    final cedulaCtrl = TextEditingController(text: (medico?['cedula'] ?? '').toString());
    final nombreCtrl = TextEditingController(text: (medico?['nombre'] ?? '').toString());
    final apellidoCtrl = TextEditingController(text: (medico?['apellido'] ?? '').toString());
    final whatsappCtrl = TextEditingController(text: (medico?['whatsapp'] ?? '').toString());
    final emailCtrl = TextEditingController(text: (medico?['email'] ?? '').toString());
    final espCtrl = TextEditingController(text: (medico?['especialidad'] ?? '').toString());
    final mppsCtrl = TextEditingController(text: (medico?['mpps'] ?? '').toString());
    final cmmCtrl = TextEditingController(text: (medico?['cmm'] ?? '').toString());
    final univCtrl = TextEditingController(text: (medico?['universidad'] ?? '').toString());
    final estadoCtrl = TextEditingController(text: (medico?['estado'] ?? '').toString());
    final dirCtrl = TextEditingController(text: (medico?['direccion_detalle'] ?? '').toString());

    bool guardando = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return AlertDialog(
              backgroundColor: tema.surface,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  Icon(Icons.medical_services_outlined, color: tema.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      esEdicion ? 'Editar Especialista' : 'Registrar Nuevo Médico',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: tema.textPrimary),
                    ),
                  ),
                  IconButton(
                    onPressed: guardando ? null : () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
              content: SizedBox(
                width: 560,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          SizedBox(
                            width: 95,
                            child: DropdownButtonFormField<String>(
                              initialValue: tipoId,
                              decoration: const InputDecoration(labelText: 'Tipo', border: OutlineInputBorder()),
                              items: ['V', 'E', 'J', 'P']
                                  .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                                  .toList(),
                              onChanged: (v) => setModalState(() => tipoId = v ?? 'V'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: cedulaCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Cédula / RIF *',
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: sexo,
                              decoration: const InputDecoration(labelText: 'Género', border: OutlineInputBorder()),
                              items: ['Femenino', 'Masculino']
                                  .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                                  .toList(),
                              onChanged: (v) => setModalState(() => sexo = v ?? 'Femenino'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: nombreCtrl,
                              decoration: const InputDecoration(labelText: 'Nombre *', border: OutlineInputBorder()),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: apellidoCtrl,
                              decoration: const InputDecoration(labelText: 'Apellido *', border: OutlineInputBorder()),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: whatsappCtrl,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(
                                labelText: 'WhatsApp (ej. 58412...) *',
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: emailCtrl,
                              keyboardType: TextInputType.emailAddress,
                              decoration: const InputDecoration(labelText: 'Correo Electrónico', border: OutlineInputBorder()),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (_especialidades.isNotEmpty)
                        DropdownButtonFormField<String>(
                          initialValue: _especialidades.any((e) => (e is Map ? e['nombre'] : e).toString() == espCtrl.text)
                              ? espCtrl.text
                              : null,
                          decoration: const InputDecoration(labelText: 'Especialidad Médica', border: OutlineInputBorder()),
                          items: _especialidades.map((e) {
                            final nom = (e is Map ? e['nombre'] : e).toString();
                            return DropdownMenuItem(value: nom, child: Text(nom));
                          }).toList(),
                          onChanged: (v) => setModalState(() => espCtrl.text = v ?? ''),
                        )
                      else
                        TextField(
                          controller: espCtrl,
                          decoration: const InputDecoration(labelText: 'Especialidad Médica', border: OutlineInputBorder()),
                        ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: mppsCtrl,
                              decoration: const InputDecoration(labelText: 'Registro MPPS', border: OutlineInputBorder()),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: cmmCtrl,
                              decoration: const InputDecoration(labelText: 'Colegio Médicos (CMM)', border: OutlineInputBorder()),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: univCtrl,
                              decoration: const InputDecoration(labelText: 'Universidad', border: OutlineInputBorder()),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: estatus,
                              decoration: const InputDecoration(labelText: 'Estado Cuenta', border: OutlineInputBorder()),
                              items: const [
                                DropdownMenuItem(value: 'activo', child: Text('Activo')),
                                DropdownMenuItem(value: 'pendiente', child: Text('Pendiente')),
                                DropdownMenuItem(value: 'suspendido', child: Text('Suspendido')),
                                DropdownMenuItem(value: 'inactivo', child: Text('Inactivo')),
                              ],
                              onChanged: (v) => setModalState(() => estatus = v ?? 'activo'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: estadoCtrl,
                              decoration: const InputDecoration(labelText: 'Estado / Región', border: OutlineInputBorder()),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: dirCtrl,
                              decoration: const InputDecoration(labelText: 'Dirección / Consultorio', border: OutlineInputBorder()),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: guardando ? null : () => Navigator.pop(ctx),
                  child: Text('Cancelar', style: TextStyle(color: tema.textSecondary)),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tema.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  ),
                  onPressed: guardando
                      ? null
                      : () async {
                          if (nombreCtrl.text.trim().isEmpty ||
                              cedulaCtrl.text.trim().isEmpty ||
                              whatsappCtrl.text.trim().isEmpty) {
                            _notificar('Cédula, nombre y WhatsApp son obligatorios.', esError: true);
                            return;
                          }
                          setModalState(() => guardando = true);

                          final payload = {
                            if (esEdicion) 'id': medico['id'],
                            'rol_medico': 'gm_medico',
                            'tipo_identificacion': tipoId,
                            'cedula': cedulaCtrl.text.trim(),
                            'sexo': sexo,
                            'nombre': nombreCtrl.text.trim(),
                            'apellido': apellidoCtrl.text.trim(),
                            'whatsapp': whatsappCtrl.text.trim(),
                            'email': emailCtrl.text.trim(),
                            'especialidad': espCtrl.text.trim(),
                            'mpps': mppsCtrl.text.trim(),
                            'cmm': cmmCtrl.text.trim(),
                            'universidad': univCtrl.text.trim(),
                            'estado': estadoCtrl.text.trim(),
                            'direccion_detalle': dirCtrl.text.trim(),
                            'estatus': estatus,
                          };

                          final res = await ApiService.guardarUsuarioMaster(_masterId, payload);
                          if (!ctx.mounted) return;
                          setModalState(() => guardando = false);

                          if (res is Map && res['status'] == 'success') {
                            Navigator.pop(ctx);
                            _notificar(res['mensaje'] ?? 'Especialista guardado.');
                            await _cargarTodo();
                            widget.onActualizado?.call();
                          } else {
                            _notificar(
                              (res is Map ? res['mensaje'] : null) ?? 'Error al guardar especialista.',
                              esError: true,
                            );
                          }
                        },
                  icon: guardando
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.save, size: 18),
                  label: Text(esEdicion ? 'Guardar Cambios' : 'Registrar Médico'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _abrirModalAsignarPlan(Map med) {
    final tema = AppThemeController.instance;
    if (_planes.isEmpty) {
      _notificar('Primero crea al menos un plan activo en la pestaña Planes.', esError: true);
      return;
    }

    int planSeleccionadoId = int.tryParse((_planes.first['id'] ?? '0').toString()) ?? 0;
    String metodoPago = 'Transferencia / Zelle';
    final refCtrl = TextEditingController();
    final notasCtrl = TextEditingController();
    bool guardando = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          return AlertDialog(
            backgroundColor: tema.surface,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Text(
              'Asignar Plan a Dr(a). ${med['nombre'] ?? ''} ${med['apellido'] ?? ''}',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: tema.textPrimary),
            ),
            content: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<int>(
                    initialValue: planSeleccionadoId,
                    decoration: const InputDecoration(labelText: 'Plan de Suscripción', border: OutlineInputBorder()),
                    items: _planes.map((p) {
                      final pid = int.tryParse((p['id'] ?? '0').toString()) ?? 0;
                      final nom = (p['nombre'] ?? 'Plan').toString();
                      final precio = (p['precio_usd'] ?? '0').toString();
                      final dias = (p['duracion_dias'] ?? '30').toString();
                      return DropdownMenuItem<int>(
                        value: pid,
                        child: Text('$nom (\$$precio • $dias días)'),
                      );
                    }).toList(),
                    onChanged: (v) => setModalState(() => planSeleccionadoId = v ?? planSeleccionadoId),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: metodoPago,
                    decoration: const InputDecoration(labelText: 'Método de Pago', border: OutlineInputBorder()),
                    items: const [
                      DropdownMenuItem(value: 'Transferencia / Zelle', child: Text('Transferencia / Zelle')),
                      DropdownMenuItem(value: 'Pago Móvil', child: Text('Pago Móvil')),
                      DropdownMenuItem(value: 'Efectivo USD', child: Text('Efectivo USD')),
                      DropdownMenuItem(value: 'Cortesía / Demo', child: Text('Cortesía / Demo')),
                    ],
                    onChanged: (v) => setModalState(() => metodoPago = v ?? metodoPago),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: refCtrl,
                    decoration: const InputDecoration(labelText: 'Referencia de Pago', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: notasCtrl,
                    decoration: const InputDecoration(labelText: 'Notas administrativas', border: OutlineInputBorder()),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: guardando ? null : () => Navigator.pop(ctx),
                child: Text('Cancelar', style: TextStyle(color: tema.textSecondary)),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: tema.primary, foregroundColor: Colors.white),
                onPressed: guardando
                    ? null
                    : () async {
                        setModalState(() => guardando = true);
                        final uid = int.tryParse((med['user_id'] ?? med['id'] ?? '0').toString()) ?? 0;
                        final res = await ApiService.asignarSuscripcionMaster(_masterId, {
                          'usuario_id': uid,
                          'plan_id': planSeleccionadoId,
                          'metodo_pago': metodoPago,
                          'referencia_pago': refCtrl.text.trim(),
                          'notas': notasCtrl.text.trim(),
                        });
                        if (!ctx.mounted) return;
                        setModalState(() => guardando = false);
                        if (res is Map && res['status'] == 'success') {
                          Navigator.pop(ctx);
                          _notificar(res['mensaje'] ?? 'Suscripción activada.');
                          await _cargarTodo();
                          widget.onActualizado?.call();
                        } else {
                          _notificar(
                            (res is Map ? res['mensaje'] : null) ?? 'Error al asignar plan.',
                            esError: true,
                          );
                        }
                      },
                icon: const Icon(Icons.verified_outlined, size: 18),
                label: const Text('Activar Plan'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _badgeEstatus(String estatus) {
    final est = estatus.toLowerCase().trim();
    Color bg = Colors.green.shade100;
    Color fg = Colors.green.shade900;
    String texto = 'ACTIVO';

    if (est == 'pendiente') {
      bg = Colors.amber.shade100;
      fg = Colors.amber.shade900;
      texto = 'PENDIENTE';
    } else if (est == 'suspendido') {
      bg = Colors.red.shade100;
      fg = Colors.red.shade900;
      texto = 'SUSPENDIDO';
    } else if (est == 'inactivo') {
      bg = Colors.grey.shade200;
      fg = Colors.grey.shade800;
      texto = 'INACTIVO';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(texto, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: fg)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final esEscritorio = MediaQuery.of(context).size.width >= 900;

    final activosCount = _medicos.where((m) => (m['estatus'] ?? 'activo') == 'activo').length;
    final pendientesCount = _medicos.where((m) => (m['estatus'] ?? '') == 'pendiente').length;
    final suspendidosCount = _medicos.where((m) => (m['estatus'] ?? '') == 'suspendido').length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Cabecera y botón de registro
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
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Directorio y Aprobación de Médicos',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: tema.textPrimary),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Gestiona credenciales, aprobación de cuentas, suscripciones y estatus operativo de los especialistas.',
                    style: TextStyle(fontSize: 13, color: tema.textSecondary),
                  ),
                ],
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () => _abrirModalMedico(),
                icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                label: const Text('Registrar Médico', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Mini KPIs de filtro rápido
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _chipFiltro(tema, 'Todos (${_medicos.length})', ''),
            _chipFiltro(tema, 'Activos ($activosCount)', 'activo'),
            _chipFiltro(tema, 'Pendientes ($pendientesCount)', 'pendiente'),
            _chipFiltro(tema, 'Suspendidos ($suspendidosCount)', 'suspendido'),
          ],
        ),
        const SizedBox(height: 14),

        // Barra de búsqueda
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: tema.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: tema.borderSoft),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _busquedaCtrl,
                  onSubmitted: (_) => _cargarTodo(),
                  decoration: InputDecoration(
                    hintText: 'Buscar por nombre, apellido, cédula, especialidad o WhatsApp...',
                    prefixIcon: Icon(Icons.search, color: tema.primary),
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                ),
                onPressed: _cargarTodo,
                child: const Text('Buscar'),
              ),
              if (_busquedaCtrl.text.isNotEmpty || _filtroEstatus.isNotEmpty) ...[
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Limpiar filtros',
                  onPressed: () {
                    _busquedaCtrl.clear();
                    setState(() => _filtroEstatus = '');
                    _cargarTodo();
                  },
                  icon: Icon(Icons.filter_alt_off_outlined, color: tema.textSecondary),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Listado de especialistas
        if (_cargando)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(36),
              child: CircularProgressIndicator(color: tema.primary),
            ),
          )
        else if (_medicos.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 20),
            decoration: BoxDecoration(
              color: tema.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: tema.borderSoft),
            ),
            child: Column(
              children: [
                Icon(Icons.medical_services_outlined, size: 42, color: tema.textSecondary),
                const SizedBox(height: 10),
                Text(
                  'No se encontraron especialistas con los criterios seleccionados.',
                  style: TextStyle(fontSize: 14, color: tema.textSecondary),
                ),
              ],
            ),
          )
        else if (esEscritorio)
          _construirTablaEscritorio(tema)
        else
          _construirListaMovil(tema),
      ],
    );
  }

  Widget _chipFiltro(AppThemeController tema, String label, String valor) {
    final seleccionado = _filtroEstatus == valor;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 12,
          color: seleccionado ? Colors.white : tema.textPrimary,
        ),
      ),
      selected: seleccionado,
      selectedColor: tema.primary,
      backgroundColor: tema.surface,
      onSelected: (_) {
        setState(() => _filtroEstatus = valor);
        _cargarTodo();
      },
    );
  }

  Widget _construirTablaEscritorio(AppThemeController tema) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.borderSoft),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: constraints.maxWidth),
                child: DataTable(
                  columnSpacing: 24,
                  horizontalMargin: 20,
                  dataRowMinHeight: 58,
                  dataRowMaxHeight: 72,
                  headingRowColor: WidgetStateProperty.all(tema.primary.withValues(alpha: 0.08)),
                  columns: const [
                    DataColumn(label: Text('Especialista', style: TextStyle(fontWeight: FontWeight.bold))),
                    DataColumn(label: Text('Identificación', style: TextStyle(fontWeight: FontWeight.bold))),
                    DataColumn(label: Text('Especialidad / MPPS', style: TextStyle(fontWeight: FontWeight.bold))),
                    DataColumn(label: Text('Contacto', style: TextStyle(fontWeight: FontWeight.bold))),
                    DataColumn(label: Text('Plan Activo', style: TextStyle(fontWeight: FontWeight.bold))),
                    DataColumn(label: Text('Estatus', style: TextStyle(fontWeight: FontWeight.bold))),
                    DataColumn(label: Text('Acciones', style: TextStyle(fontWeight: FontWeight.bold))),
                  ],
                  rows: _medicos.map((raw) {
                    final m = raw as Map;
                    final prefijo = (m['sexo'] ?? '').toString().toLowerCase() == 'femenino' ? 'Dra.' : 'Dr.';
                    final nombre = '$prefijo ${m['nombre'] ?? ''} ${m['apellido'] ?? ''}'.trim();
                    final cedula = '${m['tipo_identificacion'] ?? 'V'}-${m['cedula'] ?? ''}';
                    final esp = (m['especialidad'] ?? 'Sin especialidad').toString();
                    final mpps = (m['mpps'] ?? '').toString();
                    final wa = (m['whatsapp'] ?? '').toString();
                    final email = (m['email'] ?? '').toString();
                    final plan = (m['plan_activo'] ?? 'Sin plan').toString();
                    final planVence = (m['plan_vence'] ?? '').toString();
                    final estatus = (m['estatus'] ?? 'activo').toString();

                    return DataRow(
                      cells: [
                        DataCell(
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(nombre, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                              Text('ID Usuario: ${m['user_id'] ?? m['id']}', style: TextStyle(fontSize: 11, color: tema.textSecondary)),
                            ],
                          ),
                        ),
                        DataCell(Text(cedula, style: const TextStyle(fontSize: 13))),
                        DataCell(
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(esp, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                              if (mpps.isNotEmpty)
                                Text('MPPS: $mpps', style: TextStyle(fontSize: 11, color: tema.textSecondary)),
                            ],
                          ),
                        ),
                        DataCell(
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text('+$wa', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                              if (email.isNotEmpty)
                                Text(email, style: TextStyle(fontSize: 11, color: tema.textSecondary)),
                            ],
                          ),
                        ),
                        DataCell(
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(plan, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: tema.primary)),
                              if (planVence.isNotEmpty)
                                Text('Vence: $planVence', style: TextStyle(fontSize: 11, color: tema.textSecondary)),
                            ],
                          ),
                        ),
                        DataCell(_badgeEstatus(estatus)),
                        DataCell(
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (estatus == 'pendiente' || estatus == 'suspendido')
                                IconButton(
                                  tooltip: 'Aprobar / Activar Médico',
                                  onPressed: () => _cambiarEstatus(m, 'activo'),
                                  icon: Icon(Icons.check_circle_outline, color: Colors.green.shade700, size: 20),
                                ),
                              if (estatus == 'activo')
                                IconButton(
                                  tooltip: 'Suspender Médico',
                                  onPressed: () => _cambiarEstatus(m, 'suspendido'),
                                  icon: Icon(Icons.block_outlined, color: Colors.orange.shade800, size: 20),
                                ),
                              IconButton(
                                tooltip: 'Asignar Plan / Suscripción',
                                onPressed: () => _abrirModalAsignarPlan(m),
                                icon: Icon(Icons.card_membership_outlined, color: tema.primary, size: 20),
                              ),
                              IconButton(
                                tooltip: 'Editar Ficha',
                                onPressed: () => _abrirModalMedico(medico: m),
                                icon: Icon(Icons.edit_outlined, color: Colors.blue.shade700, size: 20),
                              ),
                              IconButton(
                                tooltip: 'Eliminar',
                                onPressed: () => _confirmarEliminar(m),
                                icon: Icon(Icons.delete_outline, color: Colors.red.shade700, size: 20),
                              ),
                            ],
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
      ),
    );
  }

  Widget _construirListaMovil(AppThemeController tema) {
    return Column(
      children: _medicos.map((raw) {
        final m = raw as Map;
        final prefijo = (m['sexo'] ?? '').toString().toLowerCase() == 'femenino' ? 'Dra.' : 'Dr.';
        final nombre = '$prefijo ${m['nombre'] ?? ''} ${m['apellido'] ?? ''}'.trim();
        final cedula = '${m['tipo_identificacion'] ?? 'V'}-${m['cedula'] ?? ''}';
        final esp = (m['especialidad'] ?? 'Sin especialidad').toString();
        final estatus = (m['estatus'] ?? 'activo').toString();

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: tema.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: tema.borderSoft),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(nombre, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: tema.textPrimary)),
                  ),
                  _badgeEstatus(estatus),
                ],
              ),
              const SizedBox(height: 6),
              Text('$cedula • $esp', style: TextStyle(fontSize: 12, color: tema.textSecondary)),
              const SizedBox(height: 4),
              Text('WhatsApp: +${m['whatsapp'] ?? ''}', style: TextStyle(fontSize: 12, color: tema.textPrimary)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (estatus != 'activo')
                    OutlinedButton.icon(
                      onPressed: () => _cambiarEstatus(m, 'activo'),
                      icon: const Icon(Icons.check_circle_outline, size: 16),
                      label: const Text('Activar'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () => _abrirModalAsignarPlan(m),
                    icon: const Icon(Icons.card_membership_outlined, size: 16),
                    label: const Text('Plan'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _abrirModalMedico(medico: m),
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Editar'),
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
import 'package:flutter/material.dart';
import '../../../core/api_service.dart';
import '../../../core/theme_service.dart';
import 'citas_helpers.dart';

class FormularioAgendarCitaMedico extends StatelessWidget {
  final bool esEscritorio;
  final List<dynamic> pacientes;
  final int? pacienteSeleccionadoId;
  final TextEditingController pacienteBusquedaFormCtrl;
  final DateTime fechaNuevaCita;
  final bool cargandoHorarios;
  final bool guardandoCita;
  final List<dynamic> bloquesDisponibles;
  final String? bloqueSeleccionado;
  final List<dynamic> serviciosActivos;
  final List<dynamic> serviciosSeleccionados;
  final TextEditingController procedimientoCtrl;

  final bool Function(DateTime fecha) medicoLaboraEnFecha;
  final bool Function(DateTime fecha) esOrdenLlegadaEnFecha;
  final int Function(DateTime fecha) cuposDisponiblesEnFecha;
  final int Function(DateTime fecha) cuposTotalesEnFecha;
  final int Function(DateTime fecha) citasRegistradasEnFecha;
  final String Function(Map<String, dynamic> p) etiquetaPaciente;
  final Map<String, dynamic>? Function(int id) buscarPacientePorId;

  final void Function(int? id, String texto) onSeleccionarPaciente;
  final VoidCallback onAbrirRegistroRapido;
  final VoidCallback? onIrAMisPacientes;
  final VoidCallback onSeleccionarFecha;
  final ValueChanged<String?> onCambiarBloque;
  final void Function(Map<String, dynamic> servicio, bool seleccionado)
      onToggleServicio;
  final VoidCallback onConfirmarCita;
  final VoidCallback onCerrarFormulario;

  const FormularioAgendarCitaMedico({
    super.key,
    required this.esEscritorio,
    required this.pacientes,
    required this.pacienteSeleccionadoId,
    required this.pacienteBusquedaFormCtrl,
    required this.fechaNuevaCita,
    required this.cargandoHorarios,
    required this.guardandoCita,
    required this.bloquesDisponibles,
    required this.bloqueSeleccionado,
    required this.serviciosActivos,
    required this.serviciosSeleccionados,
    required this.procedimientoCtrl,
    required this.medicoLaboraEnFecha,
    required this.esOrdenLlegadaEnFecha,
    required this.cuposDisponiblesEnFecha,
    required this.cuposTotalesEnFecha,
    required this.citasRegistradasEnFecha,
    required this.etiquetaPaciente,
    required this.buscarPacientePorId,
    required this.onSeleccionarPaciente,
    required this.onAbrirRegistroRapido,
    this.onIrAMisPacientes,
    required this.onSeleccionarFecha,
    required this.onCambiarBloque,
    required this.onToggleServicio,
    required this.onConfirmarCita,
    required this.onCerrarFormulario,
  });

  double get _montoTotalSeleccionado {
    double total = 0.0;
    for (final s in serviciosSeleccionados) {
      final raw =
          s['precio_usd'] ?? s['precio'] ?? s['monto'] ?? s['tarifa'] ?? 0;
      total += double.tryParse(raw.toString()) ?? 0.0;
    }
    return total;
  }

  String _limpiarWhatsapp(dynamic rawWa) {
    final wa = (rawWa ?? '').toString().trim();
    if (wa.isEmpty || wa.toUpperCase().startsWith('PENDIENTE')) return '';
    return wa;
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final diaHabilitado = medicoLaboraEnFecha(fechaNuevaCita);
    final esOrdenLlegada = esOrdenLlegadaEnFecha(fechaNuevaCita);
    final cuposLibres = cuposDisponiblesEnFecha(fechaNuevaCita);
    final cuposTotales = cuposTotalesEnFecha(fechaNuevaCita);
    final registradasHoy = citasRegistradasEnFecha(fechaNuevaCita);
    final listaPacientes = pacientes
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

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
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              Text(
                'Agendar Nueva Cita',
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: tema.primaryDark),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: tema.primary,
                      side: BorderSide(color: tema.borderSoft),
                      backgroundColor: tema.surface,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: onAbrirRegistroRapido,
                    icon: const Icon(Icons.person_add_alt_1, size: 16),
                    label: const Text(
                      'Nuevo Paciente (C.I.)',
                      style: TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (listaPacientes.isEmpty && onIrAMisPacientes != null)
                    TextButton.icon(
                      onPressed: onIrAMisPacientes,
                      icon: const Icon(Icons.groups_outlined, size: 17),
                      label: const Text('Ir a Mis Pacientes'),
                    ),
                ],
              ),
            ],
          ),
          const Divider(height: 22),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _construirBuscadorPaciente(tema, listaPacientes),
              SizedBox(
                width: esEscritorio ? 225 : double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: tema.surface,
                    foregroundColor: tema.textPrimary,
                    side:
                        BorderSide(color: tema.primary.withValues(alpha: 0.5)),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: onSeleccionarFecha,
                  icon:
                      Icon(Icons.calendar_today, size: 17, color: tema.primary),
                  label: Text(
                    'Fecha: ${CitasHelpers.formatearFechaVisible(fechaNuevaCita)}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              if (cargandoHorarios)
                const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2))
              else if (!diaHabilitado)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.red.shade300),
                  ),
                  child: Text(
                    'Día no laboral · Selecciona otra fecha',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Colors.red.shade800),
                  ),
                )
              else if (esOrdenLlegada)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  decoration: BoxDecoration(
                    color: cuposLibres > 0 ? tema.surface : Colors.red.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: cuposLibres > 0
                            ? tema.borderSoft
                            : Colors.red.shade300),
                  ),
                  child: Text(
                    cuposLibres > 0
                        ? 'Orden de llegada • Turno #${registradasHoy + 1} ($cuposLibres de $cuposTotales disp.)'
                        : 'Cupos agotados ($cuposTotales/$cuposTotales)',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color:
                          cuposLibres > 0 ? tema.primary : Colors.red.shade800,
                    ),
                  ),
                )
              else if (bloquesDisponibles.isNotEmpty)
                SizedBox(
                  width: esEscritorio ? 195 : double.infinity,
                  child: DropdownButtonFormField<String>(
                    initialValue: bloqueSeleccionado,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText:
                          'Horario (${bloquesDisponibles.length} disp.) *',
                      filled: true,
                      fillColor: tema.surface,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    items: bloquesDisponibles
                        .map((b) => DropdownMenuItem<String>(
                            value: b.toString(), child: Text(b.toString())))
                        .toList(),
                    onChanged: onCambiarBloque,
                  ),
                )
              else
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.orange.shade300),
                  ),
                  child: Text(
                    'Sin horarios disponibles en este día',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Colors.orange.shade900),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          _construirSelectorServicios(tema),
          const SizedBox(height: 18),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: (guardandoCita ||
                        !diaHabilitado ||
                        cuposLibres <= 0 ||
                        (!esOrdenLlegada && bloquesDisponibles.isEmpty))
                    ? null
                    : onConfirmarCita,
                icon: guardandoCita
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2),
                      )
                    : const Icon(Icons.check_circle_outline, size: 18),
                label: Text(
                  guardandoCita ? 'Guardando...' : 'Confirmar Cita',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: onCerrarFormulario,
                child: const Text('Cancelar'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _construirBuscadorPaciente(
    AppThemeController tema,
    List<Map<String, dynamic>> listaPacientes,
  ) {
    return SizedBox(
      width: esEscritorio ? 360 : double.infinity,
      child: Autocomplete<Map<String, dynamic>>(
        initialValue: TextEditingValue(text: pacienteBusquedaFormCtrl.text),
        displayStringForOption: etiquetaPaciente,
        optionsBuilder: (TextEditingValue textEditingValue) {
          final raw = textEditingValue.text.trim().toLowerCase();
          final digitsOnly = raw.replaceAll(RegExp(r'[^0-9]'), '');

          if (raw.isEmpty) return listaPacientes;

          return listaPacientes.where((p) {
            final nombreCompleto =
                '${p['nombre'] ?? ''} ${p['segundo_nombre'] ?? ''} ${p['apellido'] ?? ''} ${p['segundo_apellido'] ?? ''}'
                    .replaceAll(RegExp(r'\s+'), ' ')
                    .trim()
                    .toLowerCase();
            final tipoId =
                (p['tipo_identificacion'] ?? 'V').toString().toLowerCase();
            final ced = (p['cedula'] ?? '').toString().toLowerCase();
            final cedDigits = ced.replaceAll(RegExp(r'[^0-9]'), '');
            final wa =
                _limpiarWhatsapp(p['whatsapp'] ?? p['telefono']).toLowerCase();

            return nombreCompleto.contains(raw) ||
                ced.contains(raw) ||
                '$tipoId-$ced'.contains(raw) ||
                wa.contains(raw) ||
                (digitsOnly.isNotEmpty && cedDigits.contains(digitsOnly));
          });
        },
        onSelected: (Map<String, dynamic> seleccionado) {
          final id = int.tryParse(
                (seleccionado['user_id'] ??
                        seleccionado['paciente_id'] ??
                        seleccionado['id'] ??
                        '0')
                    .toString(),
              ) ??
              0;
          onSeleccionarPaciente(
              id > 0 ? id : null, etiquetaPaciente(seleccionado));
        },
        optionsViewBuilder: (context, onSelected, options) {
          return Align(
            alignment: Alignment.topLeft,
            child: Material(
              elevation: 6,
              borderRadius: BorderRadius.circular(10),
              color: tema.surface,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: 260,
                  maxWidth: esEscritorio
                      ? 360
                      : MediaQuery.of(context).size.width - 72,
                ),
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  shrinkWrap: true,
                  itemCount: options.length,
                  separatorBuilder: (_, __) =>
                      Divider(height: 1, color: tema.borderSoft),
                  itemBuilder: (ctx, index) {
                    final opt = options.elementAt(index);
                    final nombre =
                        '${opt['nombre'] ?? ''} ${opt['segundo_nombre'] ?? ''} ${opt['apellido'] ?? ''} ${opt['segundo_apellido'] ?? ''}'
                            .replaceAll(RegExp(r'\s+'), ' ')
                            .trim();
                    final tipoId =
                        (opt['tipo_identificacion'] ?? 'V').toString().trim();
                    final ced = (opt['cedula'] ?? '').toString().trim();
                    final wa =
                        _limpiarWhatsapp(opt['whatsapp'] ?? opt['telefono']);
                    return ListTile(
                      dense: true,
                      leading: CircleAvatar(
                        radius: 15,
                        backgroundColor: tema.primary.withValues(alpha: 0.12),
                        child: Text(
                          (nombre.isNotEmpty ? nombre[0] : 'P').toUpperCase(),
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: tema.primary),
                        ),
                      ),
                      title: Text(
                        nombre.isEmpty ? 'Paciente' : nombre,
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: tema.textPrimary),
                      ),
                      subtitle: Text(
                        '${ced.isNotEmpty ? 'CI: $tipoId-$ced' : 'Sin CI'}${wa.isNotEmpty ? ' • WA: $wa' : ''}',
                        style: TextStyle(
                            fontSize: 11.5, color: tema.textSecondary),
                      ),
                      onTap: () => onSelected(opt),
                    );
                  },
                ),
              ),
            ),
          );
        },
        fieldViewBuilder:
            (context, textController, focusNode, onFieldSubmitted) {
          if (pacienteBusquedaFormCtrl.text != textController.text &&
              !focusNode.hasFocus) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (textController.text != pacienteBusquedaFormCtrl.text) {
                textController.text = pacienteBusquedaFormCtrl.text;
              }
            });
          }
          return TextField(
            controller: textController,
            focusNode: focusNode,
            onChanged: (val) {
              pacienteBusquedaFormCtrl.text = val;
              if (pacienteSeleccionadoId != null) {
                final actual = buscarPacientePorId(pacienteSeleccionadoId!);
                if (actual != null && etiquetaPaciente(actual) != val.trim()) {
                  onSeleccionarPaciente(null, val);
                }
              }
            },
            decoration: InputDecoration(
              labelText: 'Paciente (${listaPacientes.length} disponibles) *',
              hintText: 'Escribe C.I. o nombre...',
              prefixIcon:
                  Icon(Icons.badge_outlined, color: tema.primary, size: 20),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (textController.text.isNotEmpty)
                    IconButton(
                      tooltip: 'Limpiar búsqueda',
                      icon: const Icon(Icons.clear, size: 17),
                      onPressed: () {
                        textController.clear();
                        onSeleccionarPaciente(null, '');
                      },
                    ),
                  IconButton(
                    tooltip: 'Registrar paciente nuevo por C.I.',
                    icon: Icon(Icons.person_add_alt_1,
                        color: tema.primary, size: 20),
                    onPressed: onAbrirRegistroRapido,
                  ),
                ],
              ),
              filled: true,
              fillColor: tema.surface,
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
          );
        },
      ),
    );
  }

  Widget _construirSelectorServicios(AppThemeController tema) {
    if (serviciosActivos.isEmpty) {
      return SizedBox(
        width: esEscritorio ? 270 : double.infinity,
        child: TextField(
          controller: procedimientoCtrl,
          decoration: InputDecoration(
            labelText: 'Consulta / Procedimiento',
            filled: true,
            fillColor: tema.surface,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      );
    }

    final totalUsd = _montoTotalSeleccionado;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.medical_services_outlined,
                      size: 17, color: tema.primary),
                  const SizedBox(width: 6),
                  Text(
                    'Servicios / Procedimientos Activos (selecciona uno o varios) *',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: tema.textPrimary),
                  ),
                ],
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: tema.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Total estimado: \$${totalUsd.toStringAsFixed(2)}',
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: tema.primary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: serviciosActivos.map((rawServ) {
              final serv = Map<String, dynamic>.from(rawServ as Map);
              final idServ = serv['id'] ?? serv['servicio_id'];
              final nombreServ = (serv['nombre'] ??
                      serv['servicio_nombre'] ??
                      serv['titulo'] ??
                      'Servicio')
                  .toString();
              final precioRaw = serv['precio_usd'] ??
                  serv['precio'] ??
                  serv['monto'] ??
                  serv['tarifa'] ??
                  0;
              final precio = double.tryParse(precioRaw.toString()) ?? 0.0;
              final estaSeleccionado = serviciosSeleccionados.any(
                (item) =>
                    (item['id'] ?? item['servicio_id']) == idServ &&
                    nombreServ ==
                        (item['nombre'] ??
                                item['servicio_nombre'] ??
                                item['titulo'] ??
                                'Servicio')
                            .toString(),
              );

              return FilterChip(
                selected: estaSeleccionado,
                selectedColor: tema.primary,
                checkmarkColor: Colors.white,
                backgroundColor: tema.background,
                side: BorderSide(
                    color: estaSeleccionado ? tema.primary : tema.borderSoft),
                label: Text(
                  precio > 0
                      ? '$nombreServ (\$${precio.toStringAsFixed(2)})'
                      : nombreServ,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: estaSeleccionado ? Colors.white : tema.textPrimary,
                  ),
                ),
                onSelected: (sel) => onToggleServicio(serv, sel),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class CitasModales {
  static Future<void> mostrarRegistroRapidoPaciente({
    required BuildContext context,
    required int medicoId,
    required String consultaInicial,
    required void Function(String msg, {bool esError}) onNotificar,
    required Future<void> Function(Map<String, dynamic> nuevoPaciente)
        onPacienteCreado,
  }) async {
    final tema = AppThemeController.instance;
    final soloDigitos = consultaInicial.replaceAll(RegExp(r'[^0-9]'), '');
    final soloTexto = consultaInicial.replaceAll(RegExp(r'[0-9\-]'), '').trim();

    String tipoId = 'V';
    final cedulaCtrl = TextEditingController(text: soloDigitos);
    final nombreCtrl = TextEditingController(
      text: soloTexto.isNotEmpty ? soloTexto.split(' ').first : '',
    );
    final apellidoCtrl = TextEditingController(
      text: soloTexto.split(' ').length > 1
          ? soloTexto.split(' ').sublist(1).join(' ')
          : '',
    );
    final whatsappCtrl = TextEditingController();
    bool guardandoPac = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: tema.surface,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Row(
            children: [
              Icon(Icons.person_add_alt_1, color: tema.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Registrar Paciente Rápido',
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: tema.textPrimary),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 80,
                      child: DropdownButtonFormField<String>(
                        initialValue: tipoId,
                        decoration: InputDecoration(
                          labelText: 'Tipo',
                          filled: true,
                          fillColor: tema.background,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        items: const ['V', 'E', 'J', 'P']
                            .map((t) =>
                                DropdownMenuItem(value: t, child: Text(t)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setModalState(() => tipoId = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: cedulaCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'Cédula de Identidad *',
                          hintText: 'Ej. 17146370',
                          filled: true,
                          fillColor: tema.background,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nombreCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: 'Nombre *',
                    filled: true,
                    fillColor: tema.background,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: apellidoCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: 'Apellido *',
                    filled: true,
                    fillColor: tema.background,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: whatsappCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: 'WhatsApp / Teléfono *',
                    hintText: 'Ej. +584121234567',
                    filled: true,
                    fillColor: tema.background,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: guardandoPac ? null : () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: tema.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: guardandoPac
                  ? null
                  : () async {
                      final ced = cedulaCtrl.text.trim();
                      final nom = nombreCtrl.text.trim();
                      final ape = apellidoCtrl.text.trim();
                      final wa = whatsappCtrl.text.trim();
                      if (ced.isEmpty ||
                          nom.isEmpty ||
                          ape.isEmpty ||
                          wa.isEmpty) {
                        onNotificar(
                            'Completa cédula, nombre, apellido y WhatsApp',
                            esError: true);
                        return;
                      }

                      setModalState(() => guardandoPac = true);
                      final payloadPac = {
                        'medico_id': medicoId,
                        'tipo_identificacion': tipoId,
                        'cedula': ced,
                        'nombre': nom,
                        'apellido': ape,
                        'whatsapp': wa,
                      };

                      dynamic res;
                      try {
                        res = await ApiService.crearPacienteMedico(payloadPac);
                      } catch (_) {
                        res = null;
                      }

                      if (!ctx.mounted) return;
                      setModalState(() => guardandoPac = false);

                      if (res is Map && res['status'] == 'success') {
                        final dataPac = res['data'] is Map
                            ? Map<String, dynamic>.from(res['data'])
                            : <String, dynamic>{
                                ...payloadPac,
                                'user_id': res['user_id'] ??
                                    res['paciente_id'] ??
                                    res['id'] ??
                                    0,
                              };
                        await onPacienteCreado(dataPac);
                        if (ctx.mounted) Navigator.pop(ctx);
                        onNotificar('Paciente registrado y seleccionado');
                      } else {
                        onNotificar(
                          ((res is Map ? res['mensaje'] : null) ??
                                  'No se pudo registrar el paciente')
                              .toString(),
                          esError: true,
                        );
                      }
                    },
              icon: guardandoPac
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2),
                    )
                  : const Icon(Icons.check, size: 17),
              label:
                  Text(guardandoPac ? 'Guardando...' : 'Guardar y Seleccionar'),
            ),
          ],
        ),
      ),
    );
  }

  static void mostrarDatosPaciente({
    required BuildContext context,
    required Map<String, dynamic> cita,
    required List<dynamic> pacientes,
  }) {
    final tema = AppThemeController.instance;
    final datos = CitasHelpers.obtenerDatosPacienteDeCita(cita, pacientes);
    final nombre =
        '${datos['paciente_nombre'] ?? datos['nombre'] ?? ''} ${datos['paciente_apellido'] ?? datos['apellido'] ?? ''}'
            .trim();
    final tipoId = (datos['tipo_identificacion'] ?? 'V').toString().trim();
    final cedula =
        (datos['cedula'] ?? datos['paciente_cedula'] ?? '').toString().trim();
    final identificacion =
        cedula.isNotEmpty ? '$tipoId-$cedula' : 'No registrada';
    final whatsapp = CitasHelpers.obtenerWhatsappPaciente(cita, pacientes);
    final email = (datos['email'] ??
            datos['correo'] ??
            datos['paciente_email'] ??
            'No registrado')
        .toString()
        .trim();
    final sexo = (datos['sexo'] ?? 'No especificado').toString().trim();
    final fechaNac =
        CitasHelpers.formatearFechaVisible(datos['fecha_nacimiento']);
    final direccion = (datos['direccion'] ?? 'No registrada').toString().trim();
    final alergias =
        (datos['alergias'] ?? datos['alergias_severas'] ?? 'Ninguna registrada')
            .toString()
            .trim();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: tema.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Row(
          children: [
            Icon(Icons.person_outline, color: tema.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Datos Personales del Paciente',
                style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: tema.textPrimary),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _filaDetalle(
                  tema,
                  'Nombre Completo:',
                  nombre.isEmpty
                      ? 'Paciente #${cita['paciente_id'] ?? ''}'
                      : nombre),
              _filaDetalle(tema, 'Identificación:', identificacion),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Text(
                      'WhatsApp / Teléfono: ',
                      style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          color: tema.textPrimary),
                    ),
                    Flexible(
                      child: ContactoWhatsappChip(
                        telefono: whatsapp,
                        nombrePaciente: nombre,
                        fechaCitaVisible: CitasHelpers.formatearFechaVisible(
                            cita['fecha_cita']),
                        horaCita: CitasHelpers.formatearHoraSinSegundos(
                            cita['hora_cita']),
                      ),
                    ),
                  ],
                ),
              ),
              _filaDetalle(tema, 'Correo Electrónico:',
                  email.isEmpty ? 'No registrado' : email),
              _filaDetalle(
                  tema, 'Sexo:', sexo.isEmpty ? 'No especificado' : sexo),
              _filaDetalle(tema, 'Fecha de Nacimiento:', fechaNac),
              _filaDetalle(tema, 'Dirección:',
                  direccion.isEmpty ? 'No registrada' : direccion),
              _filaDetalle(tema, 'Alergias:',
                  alergias.isEmpty ? 'Ninguna registrada' : alergias),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: tema.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  static Widget _filaDetalle(
      AppThemeController tema, String etiqueta, String valor) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: RichText(
        text: TextSpan(
          style: TextStyle(fontSize: 13.5, color: tema.textPrimary),
          children: [
            TextSpan(
                text: '$etiqueta ',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            TextSpan(text: valor, style: TextStyle(color: tema.textSecondary)),
          ],
        ),
      ),
    );
  }

  static Future<bool> confirmarEliminarCita({
    required BuildContext context,
    required Map<String, dynamic> cita,
  }) async {
    final tema = AppThemeController.instance;
    final nombrePac =
        '${cita['paciente_nombre'] ?? cita['nombre'] ?? ''} ${cita['paciente_apellido'] ?? cita['apellido'] ?? ''}'
            .trim();
    final fechaVis = CitasHelpers.formatearFechaVisible(cita['fecha_cita']);
    final horaVis = CitasHelpers.formatearHoraSinSegundos(cita['hora_cita']);

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: tema.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Row(
          children: [
            Icon(Icons.delete_outline, color: Colors.red.shade700),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Eliminar / Cancelar Cita',
                style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: tema.textPrimary),
              ),
            ),
          ],
        ),
        content: Text(
          '¿Deseas eliminar y cancelar la cita de ${nombrePac.isEmpty ? 'este paciente' : nombrePac} programada para el $fechaVis a las $horaVis?\n\nEl cupo quedará libre nuevamente en tu calendario.',
          style:
              TextStyle(fontSize: 13.5, color: tema.textSecondary, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Volver'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.delete_forever, size: 17),
            label: const Text('Sí, Eliminar Cita',
                style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    return confirmar == true;
  }

  static Future<void> mostrarEditarCita({
    required BuildContext context,
    required Map<String, dynamic> cita,
    required List<dynamic> serviciosActivos,
    required List<dynamic> serviciosMedico,
    required bool Function(DateTime fecha) medicoLaboraEnFecha,
    required bool Function(DateTime fecha) esOrdenLlegadaEnFecha,
    required bool Function(DateTime fecha) fechaEsAgendable,
    required DateTime Function(DateTime desde) proximaFechaHabilitada,
    required Future<List<String>> Function(DateTime fecha, {int? excluirCitaId})
        obtenerBloquesDisponibles,
    required Future<void> Function({
      required Map<String, dynamic> citaOriginal,
      required String nuevaFechaIso,
      required String nuevaHora,
      required String nuevoProc,
      required double nuevoMonto,
      required String nuevoEstado,
    }) onGuardarCambios,
  }) async {
    final tema = AppThemeController.instance;
    final citaId =
        int.tryParse((cita['id'] ?? cita['cita_id'] ?? '0').toString()) ?? 0;
    final nombrePac =
        '${cita['paciente_nombre'] ?? cita['nombre'] ?? ''} ${cita['paciente_apellido'] ?? cita['apellido'] ?? ''}'
            .trim();
    final estadoActual =
        CitasHelpers.normalizarEstado(cita['estado_cita'] ?? cita['estado']);

    final rawFecha =
        (cita['fecha_cita'] ?? '').toString().trim().split(' ').first;
    DateTime fechaEdit =
        DateTime.tryParse(rawFecha) ?? proximaFechaHabilitada(DateTime.now());
    fechaEdit = DateTime(fechaEdit.year, fechaEdit.month, fechaEdit.day);

    final horaOriginal =
        CitasHelpers.formatearHoraSinSegundos(cita['hora_cita']);
    String? horaEdit = horaOriginal != '-' ? horaOriginal : null;

    final procOriginal =
        CitasHelpers.obtenerTextoProcedimientoCita(cita, serviciosMedico);
    final procEditCtrl = TextEditingController(text: procOriginal);
    final montoOriginal = CitasHelpers.obtenerMontoNumericoUsd(cita);
    final montoEditCtrl = TextEditingController(
        text: montoOriginal > 0 ? montoOriginal.toStringAsFixed(2) : '');

    final List<Map<String, dynamic>> serviciosEditSeleccionados = [];
    if (serviciosActivos.isNotEmpty) {
      final partesProc =
          procOriginal.split('+').map((e) => e.trim().toLowerCase()).toList();
      for (final rawS in serviciosActivos) {
        final s = Map<String, dynamic>.from(rawS as Map);
        final nom = (s['nombre'] ?? s['servicio_nombre'] ?? s['titulo'] ?? '')
            .toString()
            .trim()
            .toLowerCase();
        if (nom.isNotEmpty && partesProc.contains(nom)) {
          serviciosEditSeleccionados.add(s);
        }
      }
    }

    List<String> bloquesEdit = await obtenerBloquesDisponibles(
      fechaEdit,
      excluirCitaId: citaId,
    );
    if (horaEdit != null &&
        horaEdit.isNotEmpty &&
        !bloquesEdit.contains(horaEdit) &&
        !esOrdenLlegadaEnFecha(fechaEdit)) {
      bloquesEdit = [horaEdit, ...bloquesEdit];
    }
    if ((horaEdit == null || !bloquesEdit.contains(horaEdit)) &&
        bloquesEdit.isNotEmpty) {
      horaEdit = bloquesEdit.first;
    }

    bool cargandoBloquesModal = false;
    bool guardandoEdicion = false;

    if (!context.mounted) return;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final diaHabilitado = medicoLaboraEnFecha(fechaEdit);
          final esOrdenLlegada = esOrdenLlegadaEnFecha(fechaEdit);
          final totalServiciosEdit =
              serviciosEditSeleccionados.fold<double>(0.0, (acc, s) {
            final raw = s['precio_usd'] ??
                s['precio'] ??
                s['monto'] ??
                s['tarifa'] ??
                0;
            return acc + (double.tryParse(raw.toString()) ?? 0.0);
          });

          return AlertDialog(
            backgroundColor: tema.surface,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            title: Row(
              children: [
                Icon(Icons.edit_calendar_outlined, color: tema.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Modificar / Reprogramar Cita',
                        style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: tema.textPrimary),
                      ),
                      Text(
                        nombrePac.isEmpty
                            ? 'Paciente #${cita['paciente_id'] ?? ''}'
                            : nombrePac,
                        style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: tema.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 460,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Fecha de la cita *',
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: tema.textPrimary),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: tema.background,
                          foregroundColor: tema.textPrimary,
                          side: BorderSide(
                              color: tema.primary.withValues(alpha: 0.5)),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () async {
                          final hoy = DateTime(DateTime.now().year,
                              DateTime.now().month, DateTime.now().day);
                          final inicial = fechaEdit.isBefore(hoy)
                              ? proximaFechaHabilitada(hoy)
                              : fechaEdit;
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: inicial,
                            firstDate: hoy,
                            lastDate: hoy.add(const Duration(days: 365)),
                            selectableDayPredicate: (DateTime day) {
                              if (CitasHelpers.formatearFechaIso(day) ==
                                  rawFecha) {
                                return true;
                              }
                              return fechaEsAgendable(day);
                            },
                          );
                          if (picked == null) return;
                          setModalState(() {
                            fechaEdit = picked;
                            cargandoBloquesModal = true;
                          });
                          final nuevosBloques = await obtenerBloquesDisponibles(
                            picked,
                            excluirCitaId: citaId,
                          );
                          if (CitasHelpers.formatearFechaIso(picked) ==
                                  rawFecha &&
                              horaOriginal != '-' &&
                              !nuevosBloques.contains(horaOriginal) &&
                              !esOrdenLlegadaEnFecha(picked)) {
                            nuevosBloques.insert(0, horaOriginal);
                          }
                          if (!ctx.mounted) return;
                          setModalState(() {
                            bloquesEdit = nuevosBloques;
                            horaEdit = nuevosBloques.isNotEmpty
                                ? nuevosBloques.first
                                : null;
                            cargandoBloquesModal = false;
                          });
                        },
                        icon: Icon(Icons.calendar_today,
                            size: 17, color: tema.primary),
                        label: Text(
                          'Fecha seleccionada: ${CitasHelpers.formatearFechaVisible(fechaEdit)}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Horario / Turno *',
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: tema.textPrimary),
                    ),
                    const SizedBox(height: 6),
                    if (cargandoBloquesModal)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Center(
                            child: CircularProgressIndicator(strokeWidth: 2)),
                      )
                    else if (!diaHabilitado)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.red.shade300),
                        ),
                        child: Text(
                          'Día no laboral · Elige otra fecha',
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.red.shade800),
                        ),
                      )
                    else if (esOrdenLlegada)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: tema.background,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: tema.borderSoft),
                        ),
                        child: Text(
                          'Modalidad por orden de llegada (hora base: ${horaEdit ?? '08:00'})',
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: tema.primary),
                        ),
                      )
                    else if (bloquesEdit.isNotEmpty)
                      DropdownButtonFormField<String>(
                        initialValue: bloquesEdit.contains(horaEdit)
                            ? horaEdit
                            : bloquesEdit.first,
                        isExpanded: true,
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: tema.background,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        items: bloquesEdit
                            .map((b) => DropdownMenuItem<String>(
                                value: b, child: Text(b)))
                            .toList(),
                        onChanged: (val) {
                          if (val != null) setModalState(() => horaEdit = val);
                        },
                      )
                    else
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.orange.shade50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.orange.shade300),
                        ),
                        child: Text(
                          'Sin bloques disponibles en esta fecha',
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.orange.shade900),
                        ),
                      ),
                    const SizedBox(height: 14),
                    if (serviciosActivos.isNotEmpty) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Servicios / Procedimientos',
                            style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                                color: tema.textPrimary),
                          ),
                          if (totalServiciosEdit > 0)
                            Text(
                              'Total: \$${totalServiciosEdit.toStringAsFixed(2)}',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: tema.primary),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: serviciosActivos.map((rawServ) {
                          final serv =
                              Map<String, dynamic>.from(rawServ as Map);
                          final idServ = serv['id'] ?? serv['servicio_id'];
                          final nombreServ = (serv['nombre'] ??
                                  serv['servicio_nombre'] ??
                                  serv['titulo'] ??
                                  'Servicio')
                              .toString();
                          final precioRaw = serv['precio_usd'] ??
                              serv['precio'] ??
                              serv['monto'] ??
                              serv['tarifa'] ??
                              0;
                          final precio =
                              double.tryParse(precioRaw.toString()) ?? 0.0;
                          final sel = serviciosEditSeleccionados.any(
                            (item) =>
                                (item['id'] ?? item['servicio_id']) == idServ &&
                                (item['nombre'] ??
                                            item['servicio_nombre'] ??
                                            item['titulo'] ??
                                            'Servicio')
                                        .toString() ==
                                    nombreServ,
                          );

                          return FilterChip(
                            selected: sel,
                            selectedColor: tema.primary,
                            checkmarkColor: Colors.white,
                            backgroundColor: tema.background,
                            label: Text(
                              precio > 0
                                  ? '$nombreServ (\$${precio.toStringAsFixed(2)})'
                                  : nombreServ,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: sel ? Colors.white : tema.textPrimary,
                              ),
                            ),
                            onSelected: (marcado) {
                              setModalState(() {
                                if (marcado) {
                                  serviciosEditSeleccionados.add(serv);
                                } else {
                                  serviciosEditSeleccionados.removeWhere(
                                    (item) =>
                                        (item['id'] ?? item['servicio_id']) ==
                                            idServ &&
                                        (item['nombre'] ??
                                                    item['servicio_nombre'] ??
                                                    item['titulo'] ??
                                                    'Servicio')
                                                .toString() ==
                                            nombreServ,
                                  );
                                }
                                if (serviciosEditSeleccionados.isNotEmpty) {
                                  procEditCtrl.text = serviciosEditSeleccionados
                                      .map((e) => (e['nombre'] ??
                                              e['servicio_nombre'] ??
                                              e['titulo'] ??
                                              '')
                                          .toString()
                                          .trim())
                                      .where((n) => n.isNotEmpty)
                                      .join(' + ');
                                  final nuevoTot = serviciosEditSeleccionados
                                      .fold<double>(0.0, (acc, e) {
                                    final r = e['precio_usd'] ??
                                        e['precio'] ??
                                        e['monto'] ??
                                        e['tarifa'] ??
                                        0;
                                    return acc +
                                        (double.tryParse(r.toString()) ?? 0.0);
                                  });
                                  montoEditCtrl.text =
                                      nuevoTot.toStringAsFixed(2);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: procEditCtrl,
                      decoration: InputDecoration(
                        labelText: 'Detalle de Procedimiento / Consulta',
                        filled: true,
                        fillColor: tema.background,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: montoEditCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Monto Estimado (USD)',
                        prefixText: '\$ ',
                        filled: true,
                        fillColor: tema.background,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: guardandoEdicion ? null : () => Navigator.pop(ctx),
                child: const Text('Cancelar'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: (guardandoEdicion ||
                        !diaHabilitado ||
                        (!esOrdenLlegada && bloquesEdit.isEmpty))
                    ? null
                    : () async {
                        final nuevaFechaIso =
                            CitasHelpers.formatearFechaIso(fechaEdit);
                        final nuevaHora = (horaEdit ?? '08:00').trim();
                        final nuevoProc = procEditCtrl.text.trim().isEmpty
                            ? 'Consulta Médica'
                            : procEditCtrl.text.trim();
                        final nuevoMonto =
                            double.tryParse(montoEditCtrl.text.trim()) ??
                                montoOriginal;
                        final nuevoEstado =
                            estadoActual.toLowerCase() == 'cancelada'
                                ? 'Reservada'
                                : estadoActual;

                        setModalState(() => guardandoEdicion = true);
                        await onGuardarCambios(
                          citaOriginal: cita,
                          nuevaFechaIso: nuevaFechaIso,
                          nuevaHora: nuevaHora,
                          nuevoProc: nuevoProc,
                          nuevoMonto: nuevoMonto,
                          nuevoEstado: nuevoEstado,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                icon: guardandoEdicion
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined, size: 17),
                label:
                    Text(guardandoEdicion ? 'Guardando...' : 'Guardar Cambios'),
              ),
            ],
          );
        },
      ),
    );
  }
}

import 'package:flutter/material.dart';
import '../../../core/theme_service.dart';
import 'citas_agendar_y_modales.dart';
import 'citas_helpers.dart';

enum RangoPeriodoCitas {
  proximoDiaLaboral,
  estaSemana,
  esteMes,
  fechaEspecifica,
  todasLasFechas,
}

class CitasTablaView extends StatelessWidget {
  final bool esEscritorio;
  final bool cargando;
  final List citasFiltradas;
  final List pacientes;
  final List servicios;
  final TextEditingController busquedaCtrl;
  final RangoPeriodoCitas rangoSeleccionado;
  final DateTime? fechaEspecifica;
  final DateTime proximoDiaLaboral;
  final String filtroEstatus;
  final Function primerNombreYApellido;
  final VoidCallback onCambioBusqueda;
  final Function onCambioRango;
  final VoidCallback onSeleccionarFechaFiltro;
  final VoidCallback onLimpiarFechaFiltro;
  final Function onCambioEstatus;
  final VoidCallback onRestablecerFiltros;
  final Function onAtenderCita;
  final Function onEditarCita;
  final Function onCambiarEstado;
  final Function onEliminarCita;

  const CitasTablaView({
    super.key,
    required this.esEscritorio,
    required this.cargando,
    required this.citasFiltradas,
    required this.pacientes,
    required this.servicios,
    required this.busquedaCtrl,
    required this.rangoSeleccionado,
    required this.fechaEspecifica,
    required this.proximoDiaLaboral,
    required this.filtroEstatus,
    required this.primerNombreYApellido,
    required this.onCambioBusqueda,
    required this.onCambioRango,
    required this.onSeleccionarFechaFiltro,
    required this.onLimpiarFechaFiltro,
    required this.onCambioEstatus,
    required this.onRestablecerFiltros,
    required this.onAtenderCita,
    required this.onEditarCita,
    required this.onCambiarEstado,
    required this.onEliminarCita,
  });

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _construirBarraFiltros(tema),
        const SizedBox(height: 14),
        _construirSubcabeceraResultados(tema, citasFiltradas.length),
        const SizedBox(height: 12),
        if (cargando)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (citasFiltradas.isEmpty)
          _construirEstadoVacio(tema)
        else if (esEscritorio)
          _construirTablaAnchoCompleto(context, tema)
        else
          _construirTarjetasMoviles(context, tema),
      ],
    );
  }

  Widget _construirBarraFiltros(AppThemeController tema) {
    final etiquetaProximo =
        'Próximo día laboral (${CitasHelpers.formatearFechaCorta(proximoDiaLaboral)})';

    final buscador = TextField(
      controller: busquedaCtrl,
      onChanged: (_) => onCambioBusqueda(),
      decoration: InputDecoration(
        hintText: 'Buscar por paciente, cédula, teléfono o servicio...',
        prefixIcon: const Icon(Icons.search_rounded, size: 20),
        suffixIcon: busquedaCtrl.text.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () {
                  busquedaCtrl.clear();
                  onCambioBusqueda();
                },
              )
            : null,
        isDense: true,
        filled: true,
        fillColor: tema.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: tema.borderSoft),
        ),
      ),
    );

    final selectorRango = DropdownButtonFormField(
      initialValue: rangoSeleccionado,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'Período / Rango',
        prefixIcon: const Icon(Icons.date_range_rounded, size: 19),
        isDense: true,
        filled: true,
        fillColor: tema.surface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      ),
      items: [
        DropdownMenuItem(
          value: RangoPeriodoCitas.proximoDiaLaboral,
          child: Text(etiquetaProximo, overflow: TextOverflow.ellipsis),
        ),
        const DropdownMenuItem(
          value: RangoPeriodoCitas.estaSemana,
          child: Text('Esta semana (Lun - Dom)'),
        ),
        const DropdownMenuItem(
          value: RangoPeriodoCitas.esteMes,
          child: Text('Este mes'),
        ),
        const DropdownMenuItem(
          value: RangoPeriodoCitas.fechaEspecifica,
          child: Text('Fecha específica...'),
        ),
        const DropdownMenuItem(
          value: RangoPeriodoCitas.todasLasFechas,
          child: Text('Todas las fechas'),
        ),
      ],
      onChanged: (val) => onCambioRango(val),
    );

    final campoFechaEspecifica = InkWell(
      onTap: onSeleccionarFechaFiltro,
      borderRadius: BorderRadius.circular(10),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: 'Fecha (dd/MM/yyyy)',
          prefixIcon: const Icon(Icons.calendar_today_rounded, size: 17),
          suffixIcon: fechaEspecifica != null
              ? IconButton(
                  tooltip: 'Limpiar fecha específica',
                  icon: const Icon(Icons.clear_rounded, size: 18),
                  onPressed: onLimpiarFechaFiltro,
                )
              : null,
          isDense: true,
          filled: true,
          fillColor: tema.surface,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        ),
        child: Text(
          fechaEspecifica != null
              ? CitasHelpers.formatearFechaVisible(fechaEspecifica!)
              : 'Elegir fecha',
          style: TextStyle(
            fontSize: 13.5,
            color:
                fechaEspecifica != null ? tema.textPrimary : tema.textSecondary,
          ),
        ),
      ),
    );

    final selectorEstatus = DropdownButtonFormField(
      initialValue: filtroEstatus,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'Estatus',
        prefixIcon: const Icon(Icons.filter_list_rounded, size: 19),
        isDense: true,
        filled: true,
        fillColor: tema.surface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      ),
      items: [
        const DropdownMenuItem(
            value: 'proximas', child: Text('Próximas / Activas')),
        const DropdownMenuItem(
            value: 'historial', child: Text('Historial / Cerradas')),
        const DropdownMenuItem(
            value: 'todos', child: Text('Todos los estatus')),
        ...CitasHelpers.estadosDisponibles.map(
          (e) => DropdownMenuItem(value: e, child: Text(e)),
        ),
      ],
      onChanged: (val) => onCambioEstatus(val),
    );

    final mostrarCampoFecha =
        rangoSeleccionado == RangoPeriodoCitas.fechaEspecifica ||
            fechaEspecifica != null;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.borderSoft),
      ),
      child: !esEscritorio
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                buscador,
                const SizedBox(height: 10),
                selectorRango,
                if (mostrarCampoFecha) ...[
                  const SizedBox(height: 10),
                  campoFechaEspecifica,
                ],
                const SizedBox(height: 10),
                selectorEstatus,
              ],
            )
          : Row(
              children: [
                Expanded(flex: 3, child: buscador),
                const SizedBox(width: 12),
                Expanded(flex: 2, child: selectorRango),
                if (mostrarCampoFecha) ...[
                  const SizedBox(width: 12),
                  Expanded(flex: 2, child: campoFechaEspecifica),
                ],
                const SizedBox(width: 12),
                Expanded(flex: 2, child: selectorEstatus),
              ],
            ),
    );
  }

  Widget _construirSubcabeceraResultados(AppThemeController tema, int total) {
    String desc;
    switch (rangoSeleccionado) {
      case RangoPeriodoCitas.proximoDiaLaboral:
        desc =
            'Próximo día laboral: ${CitasHelpers.formatearFechaVisible(proximoDiaLaboral)}';
        break;
      case RangoPeriodoCitas.estaSemana:
        desc = 'Semana en curso (Lunes a Domingo)';
        break;
      case RangoPeriodoCitas.esteMes:
        desc = 'Mes actual';
        break;
      case RangoPeriodoCitas.fechaEspecifica:
        desc = fechaEspecifica != null
            ? 'Fecha: ${CitasHelpers.formatearFechaVisible(fechaEspecifica!)}'
            : 'Fecha específica';
        break;
      case RangoPeriodoCitas.todasLasFechas:
        desc = 'Todas las fechas registradas';
        break;
    }

    final hayFiltrosActivos =
        rangoSeleccionado != RangoPeriodoCitas.proximoDiaLaboral ||
            filtroEstatus != 'proximas' ||
            busquedaCtrl.text.isNotEmpty;

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      children: [
        Text(
          '$total ${total == 1 ? "cita encontrada" : "citas encontradas"} • $desc',
          style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: tema.textSecondary),
        ),
        if (hayFiltrosActivos)
          TextButton.icon(
            onPressed: onRestablecerFiltros,
            icon: const Icon(Icons.restart_alt_rounded, size: 16),
            label: const Text('Restablecer filtros'),
          ),
      ],
    );
  }

  Widget _construirTablaAnchoCompleto(
      BuildContext context, AppThemeController tema) {
    final pacList =
        pacientes.whereType().map((e) => Map.from(e as Map)).toList().cast();
    final servList =
        servicios.whereType().map((e) => Map.from(e as Map)).toList().cast();

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.borderSoft),
      ),
      child: LayoutBuilder(
        builder: (context, tableConstraints) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: tableConstraints.maxWidth),
              child: DataTable(
                columnSpacing: 24,
                horizontalMargin: 18,
                headingRowColor: WidgetStateProperty.all(tema.background),
                dataRowMinHeight: 60,
                dataRowMaxHeight: 78,
                columns: const [
                  DataColumn(
                      label: Text('Fecha / Hora',
                          style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(
                      label: Text('Paciente',
                          style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(
                      label: Text('WhatsApp / Teléfono',
                          style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(
                      label: Text('Servicio / Procedimiento',
                          style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(
                      label: Text('Monto',
                          style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(
                      label: Text('Estatus',
                          style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(
                      label: Text('Acciones',
                          style: TextStyle(fontWeight: FontWeight.bold))),
                ],
                rows: citasFiltradas.map((raw) {
                  final c = Map.from(raw as Map);
                  final est = CitasHelpers.normalizarEstado(
                      c['estado_cita'] ?? c['estado']);
                  final colorEst = CitasHelpers.colorEstado(est, tema);
                  final nombrePac = primerNombreYApellido(c).toString();
                  final telefonoPac = CitasHelpers.obtenerWhatsappPaciente(
                      c.cast(), pacList.cast());
                  final fechaVis =
                      CitasHelpers.formatearFechaVisible(c['fecha_cita']);
                  final horaVis =
                      CitasHelpers.formatearHoraSinSegundos(c['hora_cita']);
                  final servicioNombre =
                      CitasHelpers.obtenerTextoProcedimientoCita(
                          c.cast(), servList.cast());
                  final montoStr = CitasHelpers.formatearMontoUsd(c.cast());
                  final esCompletada = est.toLowerCase() == 'completada';

                  return DataRow(
                    cells: [
                      DataCell(
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(fechaVis,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 13)),
                            Text(horaVis,
                                style: TextStyle(
                                    fontSize: 12, color: tema.textSecondary)),
                          ],
                        ),
                      ),
                      DataCell(
                        InkWell(
                          onTap: () => CitasModales.mostrarDatosPaciente(
                            context: context,
                            cita: c.cast(),
                            pacientes: pacList.cast(),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                nombrePac,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: tema.primaryDark,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                              if (c['pendiente_sync'] == true) ...[
                                const SizedBox(width: 6),
                                const Icon(Icons.cloud_upload_rounded,
                                    size: 15, color: Color(0xFFD97706)),
                              ],
                            ],
                          ),
                        ),
                      ),
                      DataCell(
                        ContactoWhatsappChip(
                          telefono: telefonoPac,
                          nombrePaciente: nombrePac,
                          fechaCitaVisible: fechaVis,
                          horaCita: horaVis,
                        ),
                      ),
                      DataCell(
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 260),
                          child: Text(
                            servicioNombre,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontWeight: FontWeight.w600, fontSize: 13),
                          ),
                        ),
                      ),
                      DataCell(
                        Text(montoStr,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 13)),
                      ),
                      DataCell(
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: colorEst.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            est,
                            style: TextStyle(
                                color: colorEst,
                                fontSize: 12,
                                fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!esCompletada)
                              IconButton(
                                tooltip: 'Atender en Historia Clínica',
                                icon: Icon(Icons.medical_services_rounded,
                                    color: tema.primary, size: 20),
                                onPressed: () => onAtenderCita(c),
                              ),
                            IconButton(
                              tooltip: 'Modificar / Reprogramar Cita',
                              icon: const Icon(Icons.edit_calendar_outlined,
                                  size: 19),
                              onPressed: () => onEditarCita(c),
                            ),
                            PopupMenuButton<String>(
                              tooltip: 'Cambiar estatus o eliminar',
                              icon:
                                  const Icon(Icons.more_vert_rounded, size: 20),
                              onSelected: (opcion) async {
                                if (opcion == '__eliminar__') {
                                  await onEliminarCita(c);
                                } else {
                                  await onCambiarEstado(c, opcion.toString());
                                }
                              },
                              itemBuilder: (_) => <PopupMenuEntry<String>>[
                                ...CitasHelpers.estadosDisponibles.map(
                                  (e) =>
                                      PopupMenuItem(value: e, child: Text(e)),
                                ),
                                const PopupMenuDivider(),
                                PopupMenuItem(
                                  value: '__eliminar__',
                                  child: Text(
                                    'Eliminar / Cancelar',
                                    style: TextStyle(
                                        color: Colors.red.shade700,
                                        fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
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
    );
  }

  Widget _construirTarjetasMoviles(
      BuildContext context, AppThemeController tema) {
    final pacList =
        pacientes.whereType().map((e) => Map.from(e as Map)).toList().cast();
    final servList =
        servicios.whereType().map((e) => Map.from(e as Map)).toList().cast();

    return Column(
      children: citasFiltradas.map((raw) {
        final c = Map.from(raw as Map);
        final est =
            CitasHelpers.normalizarEstado(c['estado_cita'] ?? c['estado']);
        final colorEst = CitasHelpers.colorEstado(est, tema);
        final nombrePac = primerNombreYApellido(c).toString();
        final telefonoPac =
            CitasHelpers.obtenerWhatsappPaciente(c.cast(), pacList.cast());
        final fechaVis = CitasHelpers.formatearFechaVisible(c['fecha_cita']);
        final horaVis = CitasHelpers.formatearHoraSinSegundos(c['hora_cita']);
        final servicioNombre = CitasHelpers.obtenerTextoProcedimientoCita(
            c.cast(), servList.cast());
        final montoStr = CitasHelpers.formatearMontoUsd(c.cast());
        final esCompletada = est.toLowerCase() == 'completada';

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: tema.surface,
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
                    child: InkWell(
                      onTap: () => CitasModales.mostrarDatosPaciente(
                        context: context,
                        cita: c.cast(),
                        pacientes: pacList.cast(),
                      ),
                      child: Text(
                        nombrePac,
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15.5,
                            color: tema.primaryDark),
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: colorEst.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      est,
                      style: TextStyle(
                          color: colorEst,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '$fechaVis • $horaVis  •  $montoStr',
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: tema.textSecondary),
              ),
              const SizedBox(height: 6),
              Text(
                servicioNombre,
                style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: tema.textPrimary),
              ),
              const SizedBox(height: 8),
              ContactoWhatsappChip(
                telefono: telefonoPac,
                nombrePaciente: nombrePac,
                fechaCitaVisible: fechaVis,
                horaCita: horaVis,
              ),
              const Divider(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (!esCompletada)
                    TextButton.icon(
                      onPressed: () => onAtenderCita(c),
                      icon:
                          const Icon(Icons.medical_services_rounded, size: 17),
                      label: const Text('Atender'),
                    ),
                  IconButton(
                    tooltip: 'Modificar Cita',
                    icon: const Icon(Icons.edit_calendar_outlined, size: 19),
                    onPressed: () => onEditarCita(c),
                  ),
                  PopupMenuButton<String>(
                    onSelected: (opcion) async {
                      if (opcion == '__eliminar__') {
                        await onEliminarCita(c);
                      } else {
                        await onCambiarEstado(c, opcion.toString());
                      }
                    },
                    itemBuilder: (_) => <PopupMenuEntry<String>>[
                      ...CitasHelpers.estadosDisponibles.map(
                        (e) => PopupMenuItem(value: e, child: Text(e)),
                      ),
                      const PopupMenuDivider(),
                      PopupMenuItem(
                        value: '__eliminar__',
                        child: Text(
                          'Eliminar / Cancelar',
                          style: TextStyle(
                              color: Colors.red.shade700,
                              fontWeight: FontWeight.bold),
                        ),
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

  Widget _construirEstadoVacio(AppThemeController tema) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 20),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        children: [
          Icon(Icons.event_busy_rounded,
              size: 42, color: tema.textSecondary.withValues(alpha: 0.6)),
          const SizedBox(height: 10),
          Text(
            'No hay citas que coincidan con los filtros seleccionados',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: tema.textPrimary),
          ),
          const SizedBox(height: 4),
          Text(
            'Prueba cambiando el período, seleccionando "Todas las fechas" o agendando una nueva consulta.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: tema.textSecondary),
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: onRestablecerFiltros,
            icon: const Icon(Icons.visibility_rounded, size: 17),
            label: const Text('Ver todas las citas'),
          ),
        ],
      ),
    );
  }
}

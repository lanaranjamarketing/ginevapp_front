import 'package:flutter/material.dart';
import '../../core/theme_service.dart';
import 'agendar_helpers.dart';

class AgendarPaso3Servicios extends StatelessWidget {
  final AppThemeController tema;
  final List serviciosActivos;
  final bool tieneServiciosFinanciados;
  final String filtroServicios;
  final ValueChanged<String> onFiltroChanged;
  final Map serviciosSeleccionados;
  final ValueChanged onAlternarServicio;
  final void Function(int servicioId, String modalidad) onCambiarModalidad;
  final double totalContadoUsd;
  final double totalFinanciadoUsd;
  final VoidCallback onAtras;
  final VoidCallback onContinuar;

  const AgendarPaso3Servicios({
    super.key,
    required this.tema,
    required this.serviciosActivos,
    required this.tieneServiciosFinanciados,
    required this.filtroServicios,
    required this.onFiltroChanged,
    required this.serviciosSeleccionados,
    required this.onAlternarServicio,
    required this.onCambiarModalidad,
    required this.totalContadoUsd,
    required this.totalFinanciadoUsd,
    required this.onAtras,
    required this.onContinuar,
  });

  @override
  Widget build(BuildContext context) {
    final filtrados = serviciosActivos.where((s) {
      final srv = s as Map;
      if (filtroServicios == 'individuales') return !AgendarHelpers.esCombo(srv);
      if (filtroServicios == 'combo') return AgendarHelpers.esCombo(srv);
      if (filtroServicios == 'financiado') return AgendarHelpers.esServicioFinanciable(srv);
      return true;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '3. Selecciona los Servicios o Consultas',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: tema.textPrimary),
        ),
        const SizedBox(height: 4),
        Text(
          'Puedes seleccionar uno o varios servicios y elegir modalidad de pago por cada uno.',
          style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Todos'),
              selected: filtroServicios == 'todos',
              selectedColor: tema.primary,
              labelStyle: TextStyle(color: filtroServicios == 'todos' ? Colors.white : tema.textPrimary),
              onSelected: (_) => onFiltroChanged('todos'),
            ),
            ChoiceChip(
              label: const Text('Individuales'),
              selected: filtroServicios == 'individuales',
              selectedColor: tema.primary,
              labelStyle: TextStyle(color: filtroServicios == 'individuales' ? Colors.white : tema.textPrimary),
              onSelected: (_) => onFiltroChanged('individuales'),
            ),
            ChoiceChip(
              label: const Text('Combo'),
              selected: filtroServicios == 'combo',
              selectedColor: tema.primary,
              labelStyle: TextStyle(color: filtroServicios == 'combo' ? Colors.white : tema.textPrimary),
              onSelected: (_) => onFiltroChanged('combo'),
            ),
            if (tieneServiciosFinanciados)
              ChoiceChip(
                label: const Text('Financiado'),
                selected: filtroServicios == 'financiado',
                selectedColor: tema.primary,
                labelStyle: TextStyle(color: filtroServicios == 'financiado' ? Colors.white : tema.textPrimary),
                onSelected: (_) => onFiltroChanged('financiado'),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (filtrados.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: tema.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tema.borderSoft),
            ),
            child: Text(
              'No hay servicios disponibles en esta categoría.',
              textAlign: TextAlign.center,
              style: TextStyle(color: tema.textSecondary),
            ),
          )
        else
          ...filtrados.map((s) {
            final srv = s as Map;
            final id = int.tryParse((srv['id'] ?? '0').toString()) ?? 0;
            final nombre = (srv['nombre'] ?? srv['nombre_servicio'] ?? 'Servicio').toString();
            final desc = (srv['descripcion'] ?? '').toString();
            final precio = double.tryParse((srv['precio_usd'] ?? srv['precio'] ?? '0').toString()) ?? 0.0;
            final financiable = AgendarHelpers.esServicioFinanciable(srv);
            final cuotasCfg = int.tryParse((srv['cantidad_cuotas'] ?? srv['cuotas'] ?? '2').toString()) ?? 2;

            final seleccionado = serviciosSeleccionados.containsKey(id);
            final itemSel = seleccionado ? (serviciosSeleccionados[id] as Map) : null;
            final modalidadActual = itemSel != null ? itemSel['modalidad'].toString() : 'contado';

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: seleccionado ? tema.primary.withValues(alpha: 0.06) : tema.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: seleccionado ? tema.primary : tema.borderSoft,
                  width: seleccionado ? 1.6 : 1.0,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    onTap: () => onAlternarServicio(srv),
                    child: Row(
                      children: [
                        Checkbox(
                          value: seleccionado,
                          activeColor: tema.primary,
                          onChanged: (_) => onAlternarServicio(srv),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                nombre,
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: tema.textPrimary),
                              ),
                              if (desc.isNotEmpty)
                                Text(desc, style: TextStyle(fontSize: 12, color: tema.textSecondary)),
                            ],
                          ),
                        ),
                        Text(
                          '\$${precio.toStringAsFixed(2)}',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: tema.primary),
                        ),
                      ],
                    ),
                  ),
                  if (seleccionado && financiable) ...[
                    const Divider(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ChoiceChip(
                          label: const Text('De Contado'),
                          selected: modalidadActual == 'contado',
                          selectedColor: tema.primary,
                          labelStyle: TextStyle(
                            fontSize: 12,
                            color: modalidadActual == 'contado' ? Colors.white : tema.textPrimary,
                          ),
                          onSelected: (_) => onCambiarModalidad(id, 'contado'),
                        ),
                        ChoiceChip(
                          label: Text(
                            'Financiado ($cuotasCfg cuotas de \$${(precio / cuotasCfg).toStringAsFixed(2)})',
                          ),
                          selected: modalidadActual == 'financiado',
                          selectedColor: tema.primary,
                          labelStyle: TextStyle(
                            fontSize: 12,
                            color: modalidadActual == 'financiado' ? Colors.white : tema.textPrimary,
                          ),
                          onSelected: (_) => onCambiarModalidad(id, 'financiado'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            );
          }),
        if (serviciosSeleccionados.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: tema.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tema.borderSoft),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Servicios seleccionados: ${serviciosSeleccionados.length}',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: tema.textPrimary),
                ),
                if (totalContadoUsd > 0)
                  Text(
                    'Total De Contado: \$${totalContadoUsd.toStringAsFixed(2)} USD',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: tema.primary),
                  ),
                if (totalFinanciadoUsd > 0)
                  Text(
                    'Total Financiado: \$${totalFinanciadoUsd.toStringAsFixed(2)} USD',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.orange.shade800),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: onAtras,
              icon: const Icon(Icons.arrow_back, size: 17),
              label: const Text('Atrás'),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: onContinuar,
                icon: const Icon(Icons.calendar_month, size: 18),
                label: const Text('Elegir Fecha y Sede', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
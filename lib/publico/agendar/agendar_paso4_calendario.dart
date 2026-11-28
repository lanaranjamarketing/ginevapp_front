import 'package:flutter/material.dart';
import '../../core/theme_service.dart';
import 'agendar_helpers.dart';

class AgendarPaso4Calendario extends StatelessWidget {
  final AppThemeController tema;
  final bool tieneFinanciamiento;
  final DateTime fechaMinima;
  final DateTime mesVisible;
  final VoidCallback onMesAnterior;
  final VoidCallback onMesSiguiente;
  final bool cargandoMes;
  final Map cuposPorFechaIso;
  final DateTime? fechaSeleccionada;
  final ValueChanged<DateTime> onSeleccionarDia;
  final String nombreSedeActiva;
  final String direccionSedeActiva;
  final bool cargandoHorasDia;
  final bool esOrdenLlegada;
  final String rangoOrdenLlegada;
  final List bloquesHorarios;
  final String? horaSeleccionada;
  final ValueChanged<String> onSeleccionarHora;
  final VoidCallback onAtras;
  final VoidCallback onContinuar;

  const AgendarPaso4Calendario({
    super.key,
    required this.tema,
    required this.tieneFinanciamiento,
    required this.fechaMinima,
    required this.mesVisible,
    required this.onMesAnterior,
    required this.onMesSiguiente,
    required this.cargandoMes,
    required this.cuposPorFechaIso,
    required this.fechaSeleccionada,
    required this.onSeleccionarDia,
    required this.nombreSedeActiva,
    required this.direccionSedeActiva,
    required this.cargandoHorasDia,
    required this.esOrdenLlegada,
    required this.rangoOrdenLlegada,
    required this.bloquesHorarios,
    required this.horaSeleccionada,
    required this.onSeleccionarHora,
    required this.onAtras,
    required this.onContinuar,
  });

  @override
  Widget build(BuildContext context) {
    final primerDiaMes = DateTime(mesVisible.year, mesVisible.month, 1);
    final diasEnMes = DateTime(mesVisible.year, mesVisible.month + 1, 0).day;
    final offsetInicio = primerDiaMes.weekday - 1;

    final celdas = [];
    for (int i = 0; i < offsetInicio; i++) {
      celdas.add(null);
    }
    for (int d = 1; d <= diasEnMes; d++) {
      celdas.add(DateTime(mesVisible.year, mesVisible.month, d));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '4. Fecha, Sede y Horario',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: tema.textPrimary),
        ),
        if (tieneFinanciamiento) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.orange.shade300),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, size: 18, color: Colors.orange.shade900),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Por financiamiento activo, la 1ra cuota se paga hoy al agendar y la última cuota coincide con el día de tu consulta. Puedes elegir fechas a partir del ${AgendarHelpers.formatearFechaLargaEs(fechaMinima)}.',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.orange.shade900),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: tema.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: tema.borderSoft),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                onPressed: onMesAnterior,
                icon: const Icon(Icons.chevron_left),
              ),
              Text(
                '${kMesesEsAgendar[mesVisible.month - 1]} ${mesVisible.year}',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: tema.textPrimary),
              ),
              IconButton(
                onPressed: onMesSiguiente,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: kDiasCortosEsAgendar.map((d) {
            return Expanded(
              child: Text(
                d.toString(),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: tema.textSecondary),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 6),
        if (cargandoMes)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator(color: tema.primary)),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: celdas.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              childAspectRatio: 0.78,
            ),
            itemBuilder: (context, idx) {
              final fecha = celdas[idx] as DateTime?;
              if (fecha == null) return const SizedBox.shrink();

              final iso = AgendarHelpers.formatearIso(fecha);
              final bloqueadoPorFecha = fecha.isBefore(fechaMinima);
              final cupos = int.tryParse((cuposPorFechaIso[iso] ?? 0).toString()) ?? 0;
              final disponible = !bloqueadoPorFecha && cupos > 0;
              final seleccionado =
                  fechaSeleccionada != null && AgendarHelpers.formatearIso(fechaSeleccionada!) == iso;

              Color bg = tema.surface;
              Color borde = tema.borderSoft;
              Color textoColor = tema.textSecondary;

              if (seleccionado) {
                bg = tema.primary;
                borde = tema.primaryDark;
                textoColor = Colors.white;
              } else if (disponible) {
                bg = Colors.green.shade50;
                borde = Colors.green.shade500;
                textoColor = Colors.green.shade900;
              }

              return InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: disponible ? () => onSeleccionarDia(fecha) : null,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: borde, width: disponible || seleccionado ? 1.5 : 1.0),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '${fecha.day}',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: textoColor),
                      ),
                      if (disponible) ...[
                        const SizedBox(height: 2),
                        Text(
                          'quedan ($cupos) cupos disponibles',
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 7.5,
                            fontWeight: FontWeight.w700,
                            color: seleccionado ? Colors.white : Colors.green.shade800,
                            height: 1.05,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        if (fechaSeleccionada != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: tema.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tema.primary.withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Fecha elegida: ${AgendarHelpers.formatearFechaLargaEs(fechaSeleccionada!)}',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: tema.primaryDark),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.local_hospital_outlined, size: 16, color: tema.primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Sede: $nombreSedeActiva',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tema.textPrimary),
                      ),
                    ),
                  ],
                ),
                if (direccionSedeActiva.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(Icons.location_on_outlined, size: 16, color: tema.textSecondary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          direccionSedeActiva,
                          style: TextStyle(fontSize: 12, color: tema.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (cargandoHorasDia)
            Center(child: CircularProgressIndicator(color: tema.primary))
          else if (esOrdenLlegada)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.green.shade400),
              ),
              child: Text(
                'Atención por orden de llegada${rangoOrdenLlegada.isNotEmpty ? ' ($rangoOrdenLlegada)' : ''}.',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.green.shade900),
              ),
            )
          else if (bloquesHorarios.isNotEmpty) ...[
            Text(
              'Selecciona tu bloque horario:',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: tema.textPrimary),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: bloquesHorarios.map((h) {
                final horaStr = h.toString();
                final sel = horaSeleccionada == horaStr;
                return ChoiceChip(
                  label: Text(horaStr),
                  selected: sel,
                  selectedColor: tema.primary,
                  labelStyle: TextStyle(
                    color: sel ? Colors.white : tema.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                  onSelected: (_) => onSeleccionarHora(horaStr),
                );
              }).toList(),
            ),
          ],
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
                icon: const Icon(Icons.arrow_forward, size: 18),
                label: const Text('Revisar Resumen', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
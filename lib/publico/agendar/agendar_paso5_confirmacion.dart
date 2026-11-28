import 'package:flutter/material.dart';
import '../../core/theme_service.dart';
import 'agendar_helpers.dart';

class AgendarPaso5Confirmacion extends StatelessWidget {
  final AppThemeController tema;
  final String nombreCompletoPaciente;
  final String documentoFormateado;
  final String whatsappNormalizado;
  final Map serviciosSeleccionados;
  final double totalContadoUsd;
  final double totalFinanciadoUsd;
  final double montoPrimeraCuotaUsd;
  final int maximoCuotasSemanales;
  final DateTime? fechaSeleccionada;
  final String nombreSedeActiva;
  final String direccionSedeActiva;
  final bool esOrdenLlegada;
  final String rangoOrdenLlegada;
  final String? horaSeleccionada;
  final bool enviandoReserva;
  final VoidCallback onAtras;
  final VoidCallback onConfirmarCita;

  const AgendarPaso5Confirmacion({
    super.key,
    required this.tema,
    required this.nombreCompletoPaciente,
    required this.documentoFormateado,
    required this.whatsappNormalizado,
    required this.serviciosSeleccionados,
    required this.totalContadoUsd,
    required this.totalFinanciadoUsd,
    required this.montoPrimeraCuotaUsd,
    required this.maximoCuotasSemanales,
    required this.fechaSeleccionada,
    required this.nombreSedeActiva,
    required this.direccionSedeActiva,
    required this.esOrdenLlegada,
    required this.rangoOrdenLlegada,
    required this.horaSeleccionada,
    required this.enviandoReserva,
    required this.onAtras,
    required this.onConfirmarCita,
  });

  @override
  Widget build(BuildContext context) {
    final horarioTexto = esOrdenLlegada
        ? 'Por orden de llegada${rangoOrdenLlegada.isNotEmpty ? ' ($rangoOrdenLlegada)' : ''}'
        : (horaSeleccionada ?? 'Por confirmar');
    final tieneFinanciamiento = totalFinanciadoUsd > 0;
    final pagoHoyTotal = totalContadoUsd + montoPrimeraCuotaUsd;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '5. Resumen y Confirmación de Cita',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: tema.textPrimary),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: tema.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: tema.borderSoft),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _filaDetalle('Paciente:', nombreCompletoPaciente),
              _filaDetalle('Documento:', documentoFormateado),
              _filaDetalle('WhatsApp:', whatsappNormalizado),
              const Divider(height: 18),
              _filaDetalle('Sede:', nombreSedeActiva),
              if (direccionSedeActiva.isNotEmpty) _filaDetalle('Dirección:', direccionSedeActiva),
              if (fechaSeleccionada != null)
                _filaDetalle('Fecha:', AgendarHelpers.formatearFechaLargaEs(fechaSeleccionada!)),
              _filaDetalle('Horario:', horarioTexto),
              const Divider(height: 18),
              Text(
                'Servicios contratados:',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: tema.textSecondary),
              ),
              const SizedBox(height: 6),
              ...serviciosSeleccionados.values.map((item) {
                final mapItem = item as Map;
                final srv = mapItem['servicio'] as Map;
                final nomSrv = (srv['nombre'] ?? srv['nombre_servicio'] ?? 'Servicio').toString();
                final precio = double.tryParse((srv['precio_usd'] ?? srv['precio'] ?? '0').toString()) ?? 0.0;
                final mod = mapItem['modalidad'].toString();
                final cuotas = int.tryParse((mapItem['cuotas'] ?? '1').toString()) ?? 1;
                final etiquetaMod = mod == 'financiado'
                    ? 'Financiado ($cuotas cuotas semanales de \$${(precio / cuotas).toStringAsFixed(2)})'
                    : 'De Contado';
                return Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '• $nomSrv ($etiquetaMod)',
                          style: TextStyle(fontSize: 12.5, color: tema.textPrimary),
                        ),
                      ),
                      Text(
                        '\$${precio.toStringAsFixed(2)}',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: tema.primary),
                      ),
                    ],
                  ),
                );
              }),
              const Divider(height: 18),
              if (totalContadoUsd > 0)
                _filaDetalle('Total De Contado:', '\$${totalContadoUsd.toStringAsFixed(2)} USD'),
              if (tieneFinanciamiento) ...[
                _filaDetalle('Total Financiado:', '\$${totalFinanciadoUsd.toStringAsFixed(2)} USD'),
                _filaDetalle(
                  '1ra Cuota (Hoy):',
                  '\$${montoPrimeraCuotaUsd.toStringAsFixed(2)} USD (al confirmar reserva)',
                ),
                if (fechaSeleccionada != null)
                  _filaDetalle(
                    'Última Cuota (#$maximoCuotasSemanales):',
                    'Día de consulta (${AgendarHelpers.formatearFechaLargaEs(fechaSeleccionada!)})',
                  ),
                if (pagoHoyTotal > 0)
                  _filaDetalle(
                    'Total a pagar hoy:',
                    '\$${pagoHoyTotal.toStringAsFixed(2)} USD',
                  ),
              ],
            ],
          ),
        ),
        if (tieneFinanciamiento) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.amber.shade400),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.gavel_rounded, size: 18, color: Colors.amber.shade900),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Condiciones de Financiamiento: La primera cuota se abona hoy al agendar y las cuotas restantes se pagan semanalmente hasta el día de tu consulta. Las citas bajo modalidad financiada no admiten cancelación ni reembolso, pero podrás reprogramar la fecha de tu consulta si lo necesitas.',
                    style: TextStyle(fontSize: 11.5, height: 1.35, color: Colors.amber.shade900),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: enviandoReserva ? null : onAtras,
              icon: const Icon(Icons.arrow_back, size: 17),
              label: const Text('Atrás'),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: enviandoReserva ? null : onConfirmarCita,
                icon: enviandoReserva
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.check_circle_outline, size: 20),
                label: Text(
                  enviandoReserva ? 'Agendando cita...' : 'Confirmar Cita',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _filaDetalle(String titulo, String valor) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 135,
            child: Text(
              titulo,
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: tema.textSecondary),
            ),
          ),
          Expanded(
            child: Text(
              valor,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tema.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

class AgendarComprobanteExito extends StatelessWidget {
  final AppThemeController tema;
  final Map respuestaCita;
  final DateTime? fechaSeleccionada;
  final String nombreSedeActiva;
  final VoidCallback onFinalizar;

  const AgendarComprobanteExito({
    super.key,
    required this.tema,
    required this.respuestaCita,
    required this.fechaSeleccionada,
    required this.nombreSedeActiva,
    required this.onFinalizar,
  });

  @override
  Widget build(BuildContext context) {
    final codigoCita =
        (respuestaCita['codigo'] ?? respuestaCita['cita_id'] ?? respuestaCita['id'] ?? '').toString();
    final tieneFinanciamiento =
        respuestaCita['tiene_financiamiento'] == true || respuestaCita['es_financiado'] == 1;
    final cuotasGeneradas = respuestaCita['cuotas'] is List ? respuestaCita['cuotas'] as List : [];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.green.shade400),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(Icons.check_circle, color: Colors.green.shade600, size: 54),
          const SizedBox(height: 10),
          Text(
            '¡Cita Agendada con Éxito!',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: tema.textPrimary),
          ),
          if (codigoCita.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Referencia #$codigoCita',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: tema.primary),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'Tu cita ha quedado registrada para el ${fechaSeleccionada != null ? AgendarHelpers.formatearFechaLargaEs(fechaSeleccionada!) : ''} en $nombreSedeActiva.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: tema.textSecondary),
          ),
          if (tieneFinanciamiento && cuotasGeneradas.isNotEmpty) ...[
            const SizedBox(height: 14),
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
                    'Cronograma de Cuotas Registrado:',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: tema.textPrimary),
                  ),
                  const SizedBox(height: 6),
                  ...cuotasGeneradas.map((c) {
                    if (c is! Map) return const SizedBox.shrink();
                    final numC = (c['numero_cuota'] ?? '').toString();
                    final totalC = (c['total_cuotas'] ?? '').toString();
                    final fechaVenc = (c['fecha_vencimiento'] ?? '').toString();
                    final monto = (c['monto_usd'] ?? '0').toString();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Cuota $numC/$totalC · Vence: $fechaVenc',
                            style: TextStyle(fontSize: 12, color: tema.textSecondary),
                          ),
                          Text(
                            '\$$monto USD',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: tema.primary),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: tema.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: onFinalizar,
            icon: const Icon(Icons.done_all, size: 18),
            label: const Text('Finalizar', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}
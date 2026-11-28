// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'package:flutter/material.dart';
import '../../core/theme_service.dart';

class PresupuestoDocDialog extends StatelessWidget {
  final Map medico;
  final String pacienteNombre;
  final String pacienteCedula;
  final String pacienteTelefono;
  final List items;
  final double tasaBcv;
  final String observaciones;
  final int validezDias;

  const PresupuestoDocDialog({
    super.key,
    required this.medico,
    required this.pacienteNombre,
    required this.pacienteCedula,
    required this.pacienteTelefono,
    required this.items,
    required this.tasaBcv,
    this.observaciones = '',
    this.validezDias = 3,
  });

  static Future mostrar(
    BuildContext context, {
    required Map medico,
    required String pacienteNombre,
    String pacienteCedula = '',
    String pacienteTelefono = '',
    required List items,
    required double tasaBcv,
    String observaciones = '',
    int validezDias = 3,
  }) {
    return showDialog(
      context: context,
      builder: (_) => PresupuestoDocDialog(
        medico: medico,
        pacienteNombre: pacienteNombre,
        pacienteCedula: pacienteCedula,
        pacienteTelefono: pacienteTelefono,
        items: items,
        tasaBcv: tasaBcv,
        observaciones: observaciones,
        validezDias: validezDias,
      ),
    );
  }

  double get _totalUsd {
    double suma = 0.0;
    for (final raw in items) {
      if (raw is! Map) continue;
      final sub = double.tryParse((raw['subtotal_usd'] ?? raw['subtotal'] ?? '').toString());
      if (sub != null && sub > 0) {
        suma += sub;
      } else {
        final cant = double.tryParse((raw['cantidad'] ?? '1').toString()) ?? 1.0;
        final prec =
            double.tryParse((raw['precio_usd'] ?? raw['precio'] ?? '0').toString()) ?? 0.0;
        suma += cant * prec;
      }
    }
    return suma;
  }

  double get _totalBs => _totalUsd * tasaBcv;

  String _escaparHtml(String texto) {
    return texto
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;');
  }

  void _imprimirOExportarPdfHtml() {
    final nombreMedico =
        _escaparHtml('${medico['nombre'] ?? ''}${medico['apellido'] ?? ''}'.trim());
    final especialidad =
        _escaparHtml((medico['especialidad'] ?? 'Ginecología y Obstetricia').toString());
    final nombrePac = _escaparHtml(pacienteNombre.isNotEmpty ? pacienteNombre : 'Paciente');
    final cedulaPac = _escaparHtml(pacienteCedula.isNotEmpty ? pacienteCedula : 'N/D');
    final telPac = _escaparHtml(pacienteTelefono.isNotEmpty ? pacienteTelefono : 'N/D');
    final obsHtml = _escaparHtml(observaciones.trim());
    final fechaHoy = DateTime.now().toString().substring(0, 10);

    final filasHtml = items.whereType().map((item) {
      final desc = _escaparHtml((item['nombre'] ?? 'Servicio').toString());
      final cant = int.tryParse((item['cantidad'] ?? '1').toString()) ?? 1;
      final precioNum =
          double.tryParse((item['precio_usd'] ?? item['precio'] ?? '0').toString()) ?? 0.0;
      final subNum = double.tryParse((item['subtotal_usd'] ?? item['subtotal'] ?? '').toString()) ??
          (precioNum * cant);
      return '<tr>'
          '<td>$desc</td>'
          '<td style="text-align:center;">$cant</td>'
          '<td style="text-align:right;">\$${precioNum.toStringAsFixed(2)}</td>'
          '<td style="text-align:right;">\$${subNum.toStringAsFixed(2)}</td>'
          '</tr>';
    }).join();

    final contenido = '''
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<title>Presupuesto Médico - $nombrePac</title>
<style>
  body { font-family: Arial, sans-serif; padding: 30px; color: #222; }
  .header { border-bottom: 2px solid #0d7377; padding-bottom: 12px; margin-bottom: 20px; display: flex; justify-content: space-between; }
  .title { font-size: 22px; font-weight: bold; color: #0d7377; }
  .box { background: #f7f9fa; border: 1px solid #dce3e6; padding: 12px; border-radius: 6px; margin-bottom: 18px; line-height: 1.6; }
  table { width: 100%; border-collapse: collapse; margin-top: 10px; }
  th { background: #0d7377; color: #fff; padding: 10px; text-align: left; }
  td { border-bottom: 1px solid #e0e0e0; padding: 9px; }
  .totales { margin-top: 18px; text-align: right; font-size: 15px; line-height: 1.6; }
  .notas { margin-top: 20px; font-size: 13px; color: #555; }
</style>
</head>
<body onload="window.print()">
  <div class="header">
    <div>
      <div class="title">PRESUPUESTO MÉDICO</div>
      <div>Dr(a). $nombreMedico &bull; $especialidad</div>
    </div>
    <div style="text-align:right;">
      <div><strong>Fecha:</strong> $fechaHoy</div>
      <div><strong>Validez:</strong> $validezDias días</div>
    </div>
  </div>
  <div class="box">
    <strong>Paciente:</strong> $nombrePac &nbsp;&nbsp;|&nbsp;&nbsp;
    <strong>Cédula:</strong> $cedulaPac &nbsp;&nbsp;|&nbsp;&nbsp;
    <strong>Teléfono:</strong> $telPac
  </div>
  <table>
    <thead>
      <tr>
        <th>Servicio / Procedimiento</th>
        <th style="text-align:center;">Cant.</th>
        <th style="text-align:right;">Precio Unit.</th>
        <th style="text-align:right;">Subtotal</th>
      </tr>
    </thead>
    <tbody>$filasHtml</tbody>
  </table>
  <div class="totales">
    <div><strong>Total USD:</strong> \$${_totalUsd.toStringAsFixed(2)}</div>
    <div><strong>Equivalente BCV (Bs. ${tasaBcv.toStringAsFixed(2)}):</strong> Bs.${_totalBs.toStringAsFixed(2)}</div>
  </div>
  ${obsHtml.isNotEmpty ? '<div class="notas"><strong>Observaciones:</strong> $obsHtml</div>' : ''}
</body>
</html>
''';

    final blob = html.Blob([contenido], 'text/html');
    final url = html.Url.createObjectUrlFromBlob(blob);
    html.window.open(url, '_blank');
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final cedulaMostrar = pacienteCedula.isNotEmpty ? pacienteCedula : 'N/D';

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      title: Row(
        children: [
          Icon(Icons.request_quote_outlined, color: tema.primary),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Vista Previa de Presupuesto Médico',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: tema.background,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: tema.borderSoft),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Paciente: ${pacienteNombre.isNotEmpty ? pacienteNombre : 'Paciente'}',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Cédula: $cedulaMostrar  •  Validez: $validezDias días',
                      style: TextStyle(fontSize: 12, color: tema.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              ...items.whereType().map((item) {
                final cant = int.tryParse((item['cantidad'] ?? '1').toString()) ?? 1;
                final prec =
                    double.tryParse((item['precio_usd'] ?? item['precio'] ?? '0').toString()) ??
                        0.0;
                final sub =
                    double.tryParse((item['subtotal_usd'] ?? item['subtotal'] ?? '').toString()) ??
                        (prec * cant);
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '${item['nombre'] ?? 'Servicio'} (x$cant)',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  trailing: Text(
                    '\$${sub.toStringAsFixed(2)}',
                    style: TextStyle(fontWeight: FontWeight.bold, color: tema.primary),
                  ),
                );
              }),
              const Divider(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'TOTAL PRESUPUESTO:',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '\$${_totalUsd.toStringAsFixed(2)} USD',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                          color: tema.primary,
                        ),
                      ),
                      Text(
                        'Bs. ${_totalBs.toStringAsFixed(2)} (BCV)',
                        style: TextStyle(fontSize: 12, color: tema.textSecondary),
                      ),
                    ],
                  ),
                ],
              ),
              if (observaciones.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Observaciones: ${observaciones.trim()}',
                  style: TextStyle(fontSize: 12, color: tema.textSecondary),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cerrar'),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: tema.primary,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          onPressed: _imprimirOExportarPdfHtml,
          icon: const Icon(Icons.print_outlined, size: 18),
          label: const Text(
            'Imprimir / Guardar PDF',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }
}
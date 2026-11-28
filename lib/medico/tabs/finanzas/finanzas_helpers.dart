import 'package:flutter/material.dart';
import '../../../core/theme_service.dart';

class FinanzasHelpers {
  static String colorAHex(Color c) {
    final rgb = c.toARGB32() & 0x00FFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0')}';
  }

  static String fmtFechaIso(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String fmtFechaDdMmYyyy(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return '-';
    final soloFecha = s.split(' ').first.split('T').first;
    final partes = soloFecha.split('-');
    if (partes.length == 3) {
      return '${partes[2].padLeft(2, '0')}/${partes[1].padLeft(2, '0')}/${partes[0]}';
    }
    return soloFecha;
  }

  static String resolverNombreCliente(Map item, List pacientes) {
    final directo = (item['cliente'] ??
            item['cliente_nombre'] ??
            item['paciente_nombre'] ??
            item['nombre_paciente'] ??
            '')
        .toString()
        .trim();
    if (directo.isNotEmpty) return directo;

    final nombre = (item['nombre'] ?? '').toString().trim();
    final apellido = (item['apellido'] ?? '').toString().trim();
    final combinado = '$nombre $apellido'.trim();
    if (combinado.isNotEmpty) return combinado;

    final pacId = (item['paciente_id'] ?? '').toString().trim();
    for (final p in pacientes) {
      if (p is Map) {
        final pid = (p['user_id'] ?? p['paciente_id'] ?? p['id'] ?? '').toString().trim();
        if (pid.isNotEmpty && pid == pacId) {
          final pn = (p['nombre'] ?? '').toString().trim();
          final pa = (p['apellido'] ?? '').toString().trim();
          final full = '$pn $pa'.trim();
          if (full.isNotEmpty) return full;
        }
      }
    }
    return pacId.isNotEmpty ? 'Paciente #$pacId' : 'Paciente';
  }

  static int contarPorVerificarCuenta(Map item) {
    final directo = int.tryParse((item['pagos_por_verificar'] ?? '').toString());
    if (directo != null) return directo;
    final reps = item['reportes_pagos'];
    if (reps is Iterable) {
      int c = 0;
      for (final r in reps) {
        if (r is Map && (r['estatus'] ?? '').toString() == 'por_verificar') c++;
      }
      return c;
    }
    return 0;
  }

  static Iterable obtenerPagosDeCuenta(
    Map cuenta, {
    required List movimientos,
    required List pacientes,
    required double tasaBcv,
    bool esPorPagar = false,
  }) {
    final lista = [];

    // 1. Reportes de cuotas enviados por el paciente (gm_pagos_cuotas)
    if (!esPorPagar && cuenta['reportes_pagos'] is Iterable) {
      for (final r in cuenta['reportes_pagos']) {
        if (r is Map) {
          final mUsd = double.tryParse((r['monto_usd'] ?? '0').toString()) ?? 0.0;
          final mBs = double.tryParse((r['monto_bs'] ?? '0').toString()) ?? (mUsd * tasaBcv);
          final cuotaNum = r['cuota_numero'] ?? 1;
          final totalCuotas = r['total_cuotas'] ?? 1;
          final metodo = (r['metodo_pago'] ?? 'Pago').toString();
          final banco = (r['banco_destino'] ?? '').toString();
          final ref = (r['referencia'] ?? '').toString();
          final obs = (r['observaciones'] ?? '').toString();
          final estatus = (r['estatus'] ?? 'por_verificar').toString();

          final detalles = <String>[
            'Cuota $cuotaNum/$totalCuotas · $metodo',
            if (banco.isNotEmpty) 'Banco: $banco',
            if (ref.isNotEmpty) 'Ref: $ref',
          ];

          lista.add({
            'pago_id': int.tryParse((r['id'] ?? '0').toString()) ?? 0,
            'fecha': (r['fecha_pago'] ?? r['fecha_creacion'] ?? '').toString(),
            'concepto': detalles.join(' · '),
            'observaciones': obs,
            'monto_usd': mUsd,
            'monto_bs': mBs,
            'estatus': estatus,
            'motivo_rechazo': (r['motivo_rechazo'] ?? '').toString(),
            'comprobante_url': (r['comprobante_url'] ?? '').toString(),
          });
        }
      }
    }

    // 2. Abonos embebidos
    final embebidos = cuenta['pagos'] ?? cuenta['abonos'] ?? cuenta['historial_pagos'];
    if (embebidos is Iterable) {
      for (final p in embebidos) {
        if (p is Map) {
          final mUsd = double.tryParse(
                  (p['monto_usd'] ?? p['haber_usd'] ?? p['debe'] ?? p['monto'] ?? '0')
                      .toString()) ??
              0.0;
          final mBs = double.tryParse(
                  (p['monto_bs'] ?? p['haber_bs'] ?? p['debe_bs'] ?? '0').toString()) ??
              (mUsd * tasaBcv);
          lista.add({
            'pago_id': 0,
            'fecha': (p['fecha'] ?? p['fecha_pago'] ?? p['created_at'] ?? '').toString(),
            'concepto':
                (p['concepto'] ?? p['descripcion'] ?? p['referencia'] ?? 'Abono registrado')
                    .toString(),
            'monto_usd': mUsd,
            'monto_bs': mBs,
            'estatus': 'aprobado',
          });
        }
      }
    }

    // 3. Fallback contra movimientos en gm_finanzas
    if (lista.isEmpty) {
      final cuentaIdStr = (cuenta['id'] ?? cuenta['cuenta_id'] ?? '').toString().trim();
      final pacIdStr = (cuenta['paciente_id'] ?? '').toString().trim();
      final entidadNombre = (esPorPagar
              ? (cuenta['proveedor'] ?? cuenta['beneficiario'] ?? '')
              : resolverNombreCliente(cuenta, pacientes))
          .toString()
          .toLowerCase();

      for (final raw in movimientos) {
        if (raw is! Map) continue;
        final cxcRef = (raw['cuenta_id'] ?? raw['cuenta_por_cobrar_id'] ?? '').toString().trim();
        final concepto = (raw['concepto'] ?? '').toString();
        final conceptoLower = concepto.toLowerCase();
        final movPacId = (raw['paciente_id'] ?? '').toString().trim();

        final esAbonoValido = esPorPagar
            ? (conceptoLower.contains('[abono cxp]') ||
                conceptoLower.contains('abono cuenta por pagar'))
            : (conceptoLower.contains('[abono cxc]') ||
                conceptoLower.contains('abono a cuenta por cobrar') ||
                conceptoLower.contains('abono cuenta por cobrar'));

        if (!esAbonoValido) continue;

        final coincideCuenta =
            cuentaIdStr.isNotEmpty && cxcRef.isNotEmpty && cxcRef == cuentaIdStr;
        final coincideEntidad = (!esPorPagar && pacIdStr.isNotEmpty && movPacId == pacIdStr) ||
            (entidadNombre.isNotEmpty && conceptoLower.contains(entidadNombre));

        if (coincideCuenta || coincideEntidad) {
          final mUsd = esPorPagar
              ? (double.tryParse((raw['haber'] ?? '0').toString()) ?? 0.0)
              : (double.tryParse((raw['debe'] ?? raw['haber'] ?? '0').toString()) ?? 0.0);
          final mBs = esPorPagar
              ? (double.tryParse((raw['haber_bs'] ?? '0').toString()) ?? (mUsd * tasaBcv))
              : (double.tryParse((raw['debe_bs'] ?? raw['haber_bs'] ?? '0').toString()) ??
                  (mUsd * tasaBcv));
          if (mUsd > 0) {
            lista.add({
              'pago_id': 0,
              'fecha': (raw['fecha'] ?? '').toString(),
              'concepto': concepto,
              'monto_usd': mUsd,
              'monto_bs': mBs,
              'estatus': 'aprobado',
            });
          }
        }
      }
    }

    return lista;
  }

  static Map extraerValoresCuenta(
    Map item, {
    required List movimientos,
    required List pacientes,
    required double tasaBcv,
  }) {
    final cuotas = int.tryParse(
            (item['cantidad_cuotas'] ?? item['cuotas_semanales'] ?? '1').toString()) ??
        1;
    final montoCuotaUsd = double.tryParse(
            (item['monto_cuota_usd'] ?? item['monto_cuota'] ?? '0').toString()) ??
        0.0;

    double totalUsd = double.tryParse(
            (item['monto_total_usd'] ??
                    item['monto_total'] ??
                    item['debe_usd'] ??
                    item['debe'] ??
                    item['haber'] ??
                    '0')
                .toString()) ??
        0.0;

    if (totalUsd <= 0 && montoCuotaUsd > 0) {
      totalUsd = montoCuotaUsd * (cuotas > 0 ? cuotas : 1);
    }

    double abonosUsd = double.tryParse(
            (item['total_abonos_usd'] ??
                    item['abonado_usd'] ??
                    item['abonado'] ??
                    item['haber_usd'] ??
                    '0')
                .toString()) ??
        0.0;

    final rawSaldo = item['saldo_pendiente_usd'] ?? item['saldo_usd'] ?? item['saldo'];
    final tieneSaldoExplicito = rawSaldo != null && rawSaldo.toString().trim().isNotEmpty;
    final double saldoExplicito =
        tieneSaldoExplicito ? (double.tryParse(rawSaldo.toString()) ?? 0.0) : 0.0;

    final pagosLista = obtenerPagosDeCuenta(
      item,
      movimientos: movimientos,
      pacientes: pacientes,
      tasaBcv: tasaBcv,
    );
    if (abonosUsd <= 0 && pagosLista.isNotEmpty) {
      double sumaPagos = 0.0;
      for (final p in pagosLista) {
        if (p is Map && (p['estatus'] ?? 'aprobado') == 'aprobado') {
          sumaPagos += double.tryParse((p['monto_usd'] ?? '0').toString()) ?? 0.0;
        }
      }
      if (sumaPagos > 0) {
        abonosUsd = sumaPagos;
      }
    }

    double saldoUsd;
    if (tieneSaldoExplicito && saldoExplicito >= 0 && (saldoExplicito > 0 || abonosUsd >= totalUsd)) {
      saldoUsd = saldoExplicito;
      if (abonosUsd <= 0 && totalUsd > saldoUsd) {
        abonosUsd = totalUsd - saldoUsd;
      }
    } else {
      saldoUsd = (totalUsd - abonosUsd).clamp(0.0, double.infinity);
    }

    final tasa = double.tryParse((item['tasa_bcv'] ?? '0').toString()) ?? 0.0;
    final tasaUsar = tasa > 0 ? tasa : tasaBcv;

    final totalBs =
        double.tryParse((item['monto_total_bs'] ?? item['debe_bs'] ?? '0').toString()) ?? 0.0;
    final abonosBs = double.tryParse((item['haber_bs'] ?? '0').toString()) ?? 0.0;
    final saldoBs =
        double.tryParse((item['saldo_pendiente_bs'] ?? item['saldo_bs'] ?? '0').toString()) ??
            0.0;

    return {
      'total_usd': totalUsd,
      'abonos_usd': abonosUsd,
      'saldo_usd': saldoUsd,
      'total_bs': totalBs > 0 ? totalBs : (totalUsd * tasaUsar),
      'abonos_bs': abonosBs > 0 ? abonosBs : (abonosUsd * tasaUsar),
      'saldo_bs': saldoBs > 0 ? saldoBs : (saldoUsd * tasaUsar),
    };
  }

  static Widget badgeEstatusReporte(String estatus) {
    switch (estatus) {
      case 'aprobado':
      case 'pagada':
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFD1FAE5),
            borderRadius: BorderRadius.circular(6),
          ),
          child: const Text('Aprobado',
              style: TextStyle(
                  fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF065F46))),
        );
      case 'por_verificar':
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFFEF3C7),
            borderRadius: BorderRadius.circular(6),
          ),
          child: const Text('Por verificar',
              style: TextStyle(
                  fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF92400E))),
        );
      case 'rechazado':
      case 'rechazada':
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFFEE2E2),
            borderRadius: BorderRadius.circular(6),
          ),
          child: const Text('Rechazado',
              style: TextStyle(
                  fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF991B1B))),
        );
      default:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFF3F4F6),
            borderRadius: BorderRadius.circular(6),
          ),
          child: const Text('Pendiente',
              style: TextStyle(
                  fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF4B5563))),
        );
    }
  }

  static Widget emptyBox(AppThemeController tema, String texto) {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Center(
        child: Text(
          texto,
          textAlign: TextAlign.center,
          style: TextStyle(color: tema.textSecondary, fontStyle: FontStyle.italic),
        ),
      ),
    );
  }

  static Widget kpiCard(
    AppThemeController tema, {
    required double ancho,
    required String titulo,
    required double usd,
    required double bs,
    required Color color,
  }) {
    return Container(
      width: ancho,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titulo,
              style: TextStyle(
                  fontSize: 11, fontWeight: FontWeight.bold, color: tema.textSecondary)),
          const SizedBox(height: 6),
          Text('\$${usd.toStringAsFixed(2)}',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: color)),
          const SizedBox(height: 2),
          Text('Bs. ${bs.toStringAsFixed(2)}',
              style: TextStyle(fontSize: 12, color: tema.textSecondary)),
        ],
      ),
    );
  }
}
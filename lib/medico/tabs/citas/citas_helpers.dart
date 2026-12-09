import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/theme_service.dart';

class CitasHelpers {
  static const Map<int, String> diasEspCorto = {
    DateTime.monday: 'Lun',
    DateTime.tuesday: 'Mar',
    DateTime.wednesday: 'Mié',
    DateTime.thursday: 'Jue',
    DateTime.friday: 'Vie',
    DateTime.saturday: 'Sáb',
    DateTime.sunday: 'Dom',
  };

  static const Map<int, String> diasInglesFull = {
    DateTime.monday: 'Monday',
    DateTime.tuesday: 'Tuesday',
    DateTime.wednesday: 'Wednesday',
    DateTime.thursday: 'Thursday',
    DateTime.friday: 'Friday',
    DateTime.saturday: 'Saturday',
    DateTime.sunday: 'Sunday',
  };

  static const List<String> estadosDisponibles = [
    'Reservada',
    'Confirmada',
    'En Espera',
    'En Consulta',
    'Completada',
    'Cancelada',
    'No Asistió',
  ];

  /// Formato ISO interno (YYYY-MM-DD) para API y comparaciones
  static String formatearFechaIso(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Formato corto DD/MM para tarjetas del slider
  static String formatearFechaCorta(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    return '$d/$m';
  }

  /// Formato estricto DD/MM/YYYY para mostrar al usuario
  static String formatearFechaVisible(dynamic raw) {
    if (raw == null) return '-';
    if (raw is DateTime) {
      final d = raw.day.toString().padLeft(2, '0');
      final m = raw.month.toString().padLeft(2, '0');
      return '$d/$m/${raw.year}';
    }
    final limpio = raw.toString().trim();
    if (limpio.isEmpty) return '-';
    final dt = DateTime.tryParse(limpio.replaceFirst(' ', 'T'));
    if (dt == null) return limpio;
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    return '$d/$m/${dt.year}';
  }

  static String formatearHoraSinSegundos(dynamic raw) {
    final limpio = (raw ?? '').toString().trim();
    if (limpio.isEmpty) return '-';
    final partes = limpio.split(':');
    if (partes.length >= 2) {
      return '${partes[0].padLeft(2, '0')}:${partes[1].padLeft(2, '0')}';
    }
    return limpio;
  }

  static DateTime parsearFechaHoraCita(Map<dynamic, dynamic> cita) {
    final rawFecha = (cita['fecha_cita'] ?? '').toString().trim().split(' ').first;
    final fecha = DateTime.tryParse(rawFecha) ?? DateTime(2099, 12, 31);
    final rawHora = formatearHoraSinSegundos(cita['hora_cita']);
    final partes = rawHora.split(':');
    final hh = partes.length >= 2 ? (int.tryParse(partes[0]) ?? 0) : 0;
    final mm = partes.length >= 2 ? (int.tryParse(partes[1]) ?? 0) : 0;
    return DateTime(fecha.year, fecha.month, fecha.day, hh, mm);
  }

  static String normalizarEstado(dynamic raw) {
    final limpio = (raw ?? 'Reservada').toString().trim();
    if (limpio.isEmpty) return 'Reservada';
    final lower = limpio.toLowerCase();
    if (lower == 'cancelled' || lower == 'cancelada') return 'Cancelada';
    if (lower == 'completada' || lower == 'atendido' || lower == 'consulta terminada') {
      return 'Completada';
    }
    if (lower == 'reservada' || lower == 'pendiente') return 'Reservada';
    if (lower == 'confirmada') return 'Confirmada';
    if (lower == 'en espera' || lower == 'en_espera') return 'En Espera';
    if (lower == 'en consulta' || lower == 'en_consulta') return 'En Consulta';
    if (lower == 'no asistio' || lower == 'no asistió' || lower == 'no_asistio') {
      return 'No Asistió';
    }
    return limpio;
  }

  static bool esCitaCerradaOFinalizada(String estado) {
    final lower = estado.toLowerCase();
    return lower == 'completada' ||
        lower == 'cancelada' ||
        lower == 'no asistió' ||
        lower == 'no asistio';
  }

  static Color colorEstado(String estado, AppThemeController tema) {
    switch (estado.toLowerCase()) {
      case 'completada':
        return Colors.green.shade700;
      case 'confirmada':
        return Colors.teal.shade700;
      case 'en consulta':
        return Colors.blue.shade700;
      case 'en espera':
        return Colors.orange.shade800;
      case 'cancelada':
      case 'no asistió':
      case 'no asistio':
        return Colors.red.shade700;
      default:
        return tema.primary;
    }
  }

  static Map<String, dynamic> obtenerDatosPacienteDeCita(
    Map<String, dynamic> cita,
    List<dynamic> pacientes,
  ) {
    final pacId = (cita['paciente_id'] ?? '').toString().trim();
    Map<String, dynamic> encontrado = {};
    if (pacId.isNotEmpty) {
      for (final p in pacientes) {
        if (p is Map) {
          final idP = (p['user_id'] ?? p['paciente_id'] ?? p['id'] ?? '').toString().trim();
          if (idP == pacId) {
            encontrado = Map<String, dynamic>.from(p);
            break;
          }
        }
      }
    }
    return {...encontrado, ...cita};
  }

  static String obtenerWhatsappPaciente(
    Map<String, dynamic> cita,
    List<dynamic> pacientes,
  ) {
    final datos = obtenerDatosPacienteDeCita(cita, pacientes);
    final wa = (datos['whatsapp'] ??
            datos['paciente_whatsapp'] ??
            datos['telefono'] ??
            datos['paciente_telefono'] ??
            datos['celular'] ??
            '')
        .toString()
        .trim();
    return wa.isEmpty ? '-' : wa;
  }

  static double obtenerMontoNumericoUsd(Map<String, dynamic> cita) {
    final raw = cita['total_usd'] ?? cita['monto_usd'] ?? cita['monto'] ?? cita['precio'] ?? 0;
    return double.tryParse(raw.toString()) ?? 0.0;
  }

  static String formatearMontoUsd(Map<String, dynamic> cita) {
    return '\$${obtenerMontoNumericoUsd(cita).toStringAsFixed(2)}';
  }

  static String obtenerTextoProcedimientoCita(
    Map<dynamic, dynamic> cita,
    List<dynamic> serviciosMedico,
  ) {
    final procActual = (cita['procedimiento'] ?? cita['servicio_nombre'] ?? '').toString().trim();
    final esGenerico = procActual.isEmpty ||
        procActual.toLowerCase() == 'servicio' ||
        procActual.toLowerCase() == 'servicios';

    if (!esGenerico) return procActual;

    final listaDirecta = cita['servicios'] ?? cita['servicios_detalle'] ?? cita['servicios_nombres'];
    if (listaDirecta is List && listaDirecta.isNotEmpty) {
      final nombres = listaDirecta
          .map((item) {
            if (item is Map) {
              return (item['nombre'] ?? item['servicio_nombre'] ?? item['titulo'] ?? '')
                  .toString()
                  .trim();
            }
            return item.toString().trim();
          })
          .where((n) => n.isNotEmpty && n.toLowerCase() != 'servicio')
          .toList();
      if (nombres.isNotEmpty) return nombres.join(' + ');
    } else if (listaDirecta is String &&
        listaDirecta.trim().isNotEmpty &&
        listaDirecta.trim().toLowerCase() != 'servicio') {
      return listaDirecta.trim();
    }

    final List<String> idsBuscar = [];
    final rawIds = cita['servicios_ids'];
    if (rawIds is List) {
      idsBuscar.addAll(rawIds.map((e) => e.toString().trim()));
    } else if (rawIds is String && rawIds.trim().isNotEmpty) {
      final limpio = rawIds.replaceAll('[', '').replaceAll(']', '').replaceAll('"', '');
      idsBuscar.addAll(limpio.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty));
    }
    final singleId = (cita['servicio_id'] ?? '').toString().trim();
    if (singleId.isNotEmpty && singleId != '0' && !idsBuscar.contains(singleId)) {
      idsBuscar.add(singleId);
    }

    if (idsBuscar.isNotEmpty && serviciosMedico.isNotEmpty) {
      final nombresMapeados = <String>[];
      for (final idBuscado in idsBuscar) {
        for (final s in serviciosMedico) {
          if (s is Map) {
            final sId = (s['id'] ?? s['servicio_id'] ?? '').toString().trim();
            if (sId == idBuscado) {
              final nom =
                  (s['nombre'] ?? s['servicio_nombre'] ?? s['titulo'] ?? '').toString().trim();
              if (nom.isNotEmpty) nombresMapeados.add(nom);
              break;
            }
          }
        }
      }
      if (nombresMapeados.isNotEmpty) return nombresMapeados.join(' + ');
    }

    return procActual.isNotEmpty ? procActual : 'Consulta Médica';
  }

  /// Normaliza el teléfono dejando solo dígitos para wa.me y tel:
  static String limpiarTelefono(String raw) {
    var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('0') && digits.length >= 10) {
      digits = '58${digits.substring(1)}';
    }
    return digits;
  }

  /// Despliega hoja de acciones móvil/web al tocar el número de teléfono/WhatsApp
  static void mostrarOpcionesContacto({
    required BuildContext context,
    required String telefonoRaw,
    required String nombrePaciente,
    String? fechaCitaVisible,
    String? horaCita,
  }) {
    final limpio = limpiarTelefono(telefonoRaw);
    if (limpio.isEmpty || telefonoRaw == '-') return;

    final tema = AppThemeController.instance;
    final saludo = StringBuffer(
      'Hola ${nombrePaciente.isEmpty ? '' : nombrePaciente}, te escribimos del consultorio médico',
    );
    if (fechaCitaVisible != null && fechaCitaVisible != '-') {
      saludo.write(' respecto a tu cita del $fechaCitaVisible');
      if (horaCita != null && horaCita != '-') {
        saludo.write(' a las $horaCita');
      }
    }
    saludo.write('.');

    showModalBottomSheet(
      context: context,
      backgroundColor: tema.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              Text(
                nombrePaciente.isEmpty ? 'Contactar Paciente' : nombrePaciente,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: tema.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '+$limpio',
                style: TextStyle(fontSize: 13.5, color: tema.textSecondary, fontWeight: FontWeight.w600),
              ),
              const Divider(height: 22),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: const Color(0xFF25D366).withValues(alpha: 0.15),
                  child: const Icon(Icons.chat_rounded, color: Color(0xFF128C7E)),
                ),
                title: const Text(
                  'Enviar mensaje por WhatsApp',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: const Text('Abre el chat directo con recordatorio de cita'),
                onTap: () async {
                  Navigator.pop(ctx);
                  final uri = Uri.parse(
                    'https://wa.me/$limpio?text=${Uri.encodeComponent(saludo.toString())}',
                  );
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: Colors.teal.withValues(alpha: 0.14),
                  child: Icon(Icons.perm_phone_msg_rounded, color: Colors.teal.shade700),
                ),
                title: const Text(
                  'Abrir WhatsApp (Llamada / Chat)',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: const Text('Abre la aplicación WhatsApp con este contacto'),
                onTap: () async {
                  Navigator.pop(ctx);
                  final uri = Uri.parse('https://wa.me/$limpio');
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: tema.primary.withValues(alpha: 0.12),
                  child: Icon(Icons.call_rounded, color: tema.primary),
                ),
                title: const Text(
                  'Llamada telefónica normal',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text('Marcar +$limpio desde el teléfono'),
                onTap: () async {
                  Navigator.pop(ctx);
                  final uri = Uri.parse('tel:+$limpio');
                  await launchUrl(uri);
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: Colors.grey.shade200,
                  child: Icon(Icons.copy_rounded, color: tema.textPrimary, size: 20),
                ),
                title: const Text(
                  'Copiar número',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: '+$limpio'));
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Número +$limpio copiado al portapapeles'),
                      backgroundColor: tema.primary,
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Chip táctil que muestra el teléfono/WhatsApp y despliega opciones al hacer clic
class ContactoWhatsappChip extends StatelessWidget {
  final String telefono;
  final String nombrePaciente;
  final String? fechaCitaVisible;
  final String? horaCita;

  const ContactoWhatsappChip({
    super.key,
    required this.telefono,
    required this.nombrePaciente,
    this.fechaCitaVisible,
    this.horaCita,
  });

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final esValido = telefono.trim().isNotEmpty && telefono.trim() != '-';

    if (!esValido) {
      return Text('-', style: TextStyle(fontSize: 13, color: tema.textSecondary));
    }

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => CitasHelpers.mostrarOpcionesContacto(
        context: context,
        telefonoRaw: telefono,
        nombrePaciente: nombrePaciente,
        fechaCitaVisible: fechaCitaVisible,
        horaCita: horaCita,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0xFF25D366).withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFF25D366).withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.phone_in_talk_rounded, size: 14, color: Color(0xFF128C7E)),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                telefono,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F6E63),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
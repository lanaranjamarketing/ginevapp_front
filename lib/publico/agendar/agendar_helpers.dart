import 'package:flutter/material.dart';
import '../../core/theme_service.dart';

const List kPaisesInternacionales = [
  {'codigo': 'VE', 'nombre': 'Venezuela', 'prefijo': '58', 'bandera': '🇻🇪'},
  {'codigo': 'CO', 'nombre': 'Colombia', 'prefijo': '57', 'bandera': '🇨🇴'},
  {'codigo': 'US', 'nombre': 'Estados Unidos / Canadá', 'prefijo': '1', 'bandera': '🇺🇸'},
  {'codigo': 'ES', 'nombre': 'España', 'prefijo': '34', 'bandera': '🇪🇸'},
  {'codigo': 'MX', 'nombre': 'México', 'prefijo': '52', 'bandera': '🇲🇽'},
  {'codigo': 'AR', 'nombre': 'Argentina', 'prefijo': '54', 'bandera': '🇦🇷'},
  {'codigo': 'CL', 'nombre': 'Chile', 'prefijo': '56', 'bandera': '🇨🇱'},
  {'codigo': 'PE', 'nombre': 'Perú', 'prefijo': '51', 'bandera': '🇵🇪'},
  {'codigo': 'EC', 'nombre': 'Ecuador', 'prefijo': '593', 'bandera': '🇪🇨'},
  {'codigo': 'PA', 'nombre': 'Panamá', 'prefijo': '507', 'bandera': '🇵🇦'},
  {'codigo': 'DO', 'nombre': 'República Dominicana', 'prefijo': '1', 'bandera': '🇩🇴'},
  {'codigo': 'BR', 'nombre': 'Brasil', 'prefijo': '55', 'bandera': '🇧🇷'},
  {'codigo': 'UY', 'nombre': 'Uruguay', 'prefijo': '598', 'bandera': '🇺🇾'},
  {'codigo': 'PY', 'nombre': 'Paraguay', 'prefijo': '595', 'bandera': '🇵🇾'},
  {'codigo': 'BO', 'nombre': 'Bolivia', 'prefijo': '591', 'bandera': '🇧🇴'},
  {'codigo': 'CR', 'nombre': 'Costa Rica', 'prefijo': '506', 'bandera': '🇨🇷'},
  {'codigo': 'GT', 'nombre': 'Guatemala', 'prefijo': '502', 'bandera': '🇬🇹'},
  {'codigo': 'HN', 'nombre': 'Honduras', 'prefijo': '504', 'bandera': '🇭🇳'},
  {'codigo': 'SV', 'nombre': 'El Salvador', 'prefijo': '503', 'bandera': '🇸🇻'},
  {'codigo': 'NI', 'nombre': 'Nicaragua', 'prefijo': '505', 'bandera': '🇳🇮'},
  {'codigo': 'PR', 'nombre': 'Puerto Rico', 'prefijo': '1', 'bandera': '🇵🇷'},
  {'codigo': 'CU', 'nombre': 'Cuba', 'prefijo': '53', 'bandera': '🇨🇺'},
  {'codigo': 'IT', 'nombre': 'Italia', 'prefijo': '39', 'bandera': '🇮🇹'},
  {'codigo': 'PT', 'nombre': 'Portugal', 'prefijo': '351', 'bandera': '🇵🇹'},
  {'codigo': 'FR', 'nombre': 'Francia', 'prefijo': '33', 'bandera': '🇫🇷'},
  {'codigo': 'DE', 'nombre': 'Alemania', 'prefijo': '49', 'bandera': '🇩🇪'},
  {'codigo': 'GB', 'nombre': 'Reino Unido', 'prefijo': '44', 'bandera': '🇬🇧'},
  {'codigo': 'AU', 'nombre': 'Australia', 'prefijo': '61', 'bandera': '🇦🇺'},
  {'codigo': 'JP', 'nombre': 'Japón', 'prefijo': '81', 'bandera': '🇯🇵'},
  {'codigo': 'CN', 'nombre': 'China', 'prefijo': '86', 'bandera': '🇨🇳'},
  {'codigo': 'IN', 'nombre': 'India', 'prefijo': '91', 'bandera': '🇮🇳'},
  {'codigo': 'AE', 'nombre': 'Emiratos Árabes', 'prefijo': '971', 'bandera': '🇦🇪'},
  {'codigo': 'SA', 'nombre': 'Arabia Saudita', 'prefijo': '966', 'bandera': '🇸🇦'},
  {'codigo': 'ZA', 'nombre': 'Sudáfrica', 'prefijo': '27', 'bandera': '🇿🇦'},
];

const List kTiposDocumentoAgendar = ['V', 'E', 'P', 'T'];

const List kMesesEsAgendar = [
  'Enero',
  'Febrero',
  'Marzo',
  'Abril',
  'Mayo',
  'Junio',
  'Julio',
  'Agosto',
  'Septiembre',
  'Octubre',
  'Noviembre',
  'Diciembre',
];

const List kDiasCortosEsAgendar = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];

class AgendarHelpers {
  static String prefijoDeCodigoPais(String codigo) {
    for (final p in kPaisesInternacionales) {
      if (p is Map && p['codigo'] == codigo) {
        return (p['prefijo'] ?? '58').toString().replaceAll('+', '');
      }
    }
    return '58';
  }

  /// Normaliza +58 + 04143774011 -> 584143774011 y elimina '+' en cualquier país
  static String normalizarWhatsapp(String codigoPais, String rawInput) {
    final prefijo = prefijoDeCodigoPais(codigoPais);
    String digitos = rawInput.replaceAll(RegExp(r'\D'), '');
    if (digitos.isEmpty) return '';

    if (digitos.startsWith('0')) {
      digitos = digitos.substring(1);
    } else if (digitos.startsWith(prefijo) && digitos.length > prefijo.length + 7) {
      final resto = digitos.substring(prefijo.length);
      if (resto.startsWith('0')) {
        digitos = resto.substring(1);
      } else {
        return digitos;
      }
    }
    return '$prefijo$digitos';
  }

  static String formatearIso(DateTime d) {
    return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  static String formatearFechaLargaEs(DateTime d) {
    return '${d.day} ${kMesesEsAgendar[d.month - 1]} ${d.year}';
  }

  static bool esServicioFinanciable(Map srv) {
    final flag = srv['permite_financiamiento'];
    final cuotas = int.tryParse((srv['cantidad_cuotas'] ?? srv['cuotas'] ?? '1').toString()) ?? 1;
    final activo = flag == true || flag == 1 || flag == '1' || flag == 'true';
    return activo && cuotas > 1;
  }

  static bool esCombo(Map srv) {
    final tipo = (srv['tipo'] ?? srv['categoria'] ?? '').toString().toLowerCase();
    return tipo.contains('combo') || srv['es_combo'] == true || srv['es_combo'] == 1;
  }

  static Widget construirBarraProgreso(AppThemeController tema, int pasoActual) {
    const etiquetas = ['Identificación', 'Registro', 'Servicios', 'Fecha/Sede', 'Confirmar'];
    final progreso = pasoActual / 5.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Paso $pasoActual de 5 · ${etiquetas[pasoActual - 1]}',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: tema.primaryDark),
            ),
            Text(
              '${(progreso * 100).round()}%',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: tema.primary),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: progreso,
            minHeight: 6,
            backgroundColor: tema.borderSoft,
            valueColor: AlwaysStoppedAnimation<Color>(tema.primary),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: List.generate(5, (idx) {
            final numPaso = idx + 1;
            final activo = numPaso == pasoActual;
            final completado = numPaso < pasoActual;
            final colorPunto = (activo || completado) ? tema.primary : tema.borderSoft;

            return Expanded(
              child: Column(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: colorPunto, shape: BoxShape.circle),
                    child: completado
                        ? const Icon(Icons.check, size: 14, color: Colors.white)
                        : Text(
                            '$numPaso',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: activo ? Colors.white : tema.textSecondary,
                            ),
                          ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    etiquetas[idx],
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: activo ? FontWeight.bold : FontWeight.normal,
                      color: activo ? tema.primary : tema.textSecondary,
                    ),
                  ),
                ],
              ),
            );
          }),
        ),
      ],
    );
  }
}
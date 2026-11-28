import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme_service.dart';
import 'agendar_helpers.dart';

class AgendarPaso1Identificacion extends StatelessWidget {
  final AppThemeController tema;
  final String tipoDocumento;
  final ValueChanged<String> onTipoDocumentoChanged;
  final TextEditingController cedulaCtrl;
  final String codigoPaisWhatsapp;
  final ValueChanged<String> onCodigoPaisChanged;
  final TextEditingController whatsappCtrl;
  final VoidCallback onWhatsappChanged;
  final bool verificandoPaciente;
  final VoidCallback onVerificarYContinuar;

  const AgendarPaso1Identificacion({
    super.key,
    required this.tema,
    required this.tipoDocumento,
    required this.onTipoDocumentoChanged,
    required this.cedulaCtrl,
    required this.codigoPaisWhatsapp,
    required this.onCodigoPaisChanged,
    required this.whatsappCtrl,
    required this.onWhatsappChanged,
    required this.verificandoPaciente,
    required this.onVerificarYContinuar,
  });

  @override
  Widget build(BuildContext context) {
    final previewNormalizado =
        AgendarHelpers.normalizarWhatsapp(codigoPaisWhatsapp, whatsappCtrl.text);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '1. Identificación del Paciente',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: tema.textPrimary),
        ),
        const SizedBox(height: 4),
        Text(
          'Ingresa tu documento y número de WhatsApp para verificar tu ficha médica.',
          style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            SizedBox(
              width: 95,
              child: DropdownButtonFormField<String>(
                initialValue: tipoDocumento,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Doc.',
                  filled: true,
                  fillColor: tema.surface,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                items: kTiposDocumentoAgendar.map((t) {
                  final str = t.toString();
                  return DropdownMenuItem<String>(value: str, child: Text(str));
                }).toList(),
                onChanged: (val) {
                  if (val != null) onTipoDocumentoChanged(val);
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: cedulaCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: 'Número de Documento *',
                  hintText: 'Ej. 18456789',
                  filled: true,
                  fillColor: tema.surface,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: codigoPaisWhatsapp,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: 'Código de Área Internacional',
            filled: true,
            fillColor: tema.surface,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
          items: kPaisesInternacionales.map((p) {
            final mp = p as Map;
            final cod = mp['codigo'].toString();
            final nom = mp['nombre'].toString();
            final pref = mp['prefijo'].toString();
            final band = (mp['bandera'] ?? '').toString();
            return DropdownMenuItem<String>(
              value: cod,
              child: Text('$band $nom (+$pref)', overflow: TextOverflow.ellipsis),
            );
          }).toList(),
          onChanged: (val) {
            if (val != null) onCodigoPaisChanged(val);
          },
        ),
        const SizedBox(height: 12),
        TextField(
          controller: whatsappCtrl,
          keyboardType: TextInputType.phone,
          onChanged: (_) => onWhatsappChanged(),
          decoration: InputDecoration(
            labelText: 'Número de WhatsApp *',
            hintText: 'Ej. 04143774011 o 4143774011',
            prefixIcon: const Icon(Icons.chat_outlined),
            filled: true,
            fillColor: tema.surface,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        if (previewNormalizado.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            'Formato internacional normalizado: $previewNormalizado',
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: tema.primary),
          ),
        ],
        const SizedBox(height: 16),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: tema.primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 15),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onPressed: verificandoPaciente ? null : onVerificarYContinuar,
          icon: verificandoPaciente
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.arrow_forward, size: 18),
          label: Text(
            verificandoPaciente ? 'Verificando paciente...' : 'Verificar y Continuar',
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }
}
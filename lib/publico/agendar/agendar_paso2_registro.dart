import 'package:flutter/material.dart';
import '../../core/theme_service.dart';

class AgendarPaso2Registro extends StatelessWidget {
  final AppThemeController tema;
  final TextEditingController primerNombreCtrl;
  final TextEditingController segundoNombreCtrl;
  final TextEditingController primerApellidoCtrl;
  final TextEditingController segundoApellidoCtrl;
  final TextEditingController fnacCtrl;
  final VoidCallback onSeleccionarFechaNacimiento;
  final int? edadCalculada;
  final String sexo;
  final ValueChanged<String> onSexoChanged;
  final TextEditingController emailCtrl;
  final VoidCallback onAtras;
  final VoidCallback onContinuar;

  const AgendarPaso2Registro({
    super.key,
    required this.tema,
    required this.primerNombreCtrl,
    required this.segundoNombreCtrl,
    required this.primerApellidoCtrl,
    required this.segundoApellidoCtrl,
    required this.fnacCtrl,
    required this.onSeleccionarFechaNacimiento,
    this.edadCalculada,
    required this.sexo,
    required this.onSexoChanged,
    required this.emailCtrl,
    required this.onAtras,
    required this.onContinuar,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '2. Registro de Paciente Nuevo',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: tema.textPrimary),
        ),
        const SizedBox(height: 4),
        Text(
          'Completa tus datos personales para crear tu ficha clínica.',
          style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: primerNombreCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'Primer Nombre *',
                  filled: true,
                  fillColor: tema.surface,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: segundoNombreCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'Segundo Nombre',
                  filled: true,
                  fillColor: tema.surface,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: primerApellidoCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'Primer Apellido *',
                  filled: true,
                  fillColor: tema.surface,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: segundoApellidoCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'Segundo Apellido',
                  filled: true,
                  fillColor: tema.surface,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: fnacCtrl,
                readOnly: true,
                onTap: onSeleccionarFechaNacimiento,
                decoration: InputDecoration(
                  labelText: 'Fecha de Nacimiento *',
                  hintText: 'Toca para seleccionar',
                  helperText: edadCalculada != null && edadCalculada! >= 0
                      ? 'Edad calculada: $edadCalculada años'
                      : null,
                  suffixIcon: Icon(Icons.calendar_today, size: 18, color: tema.primary),
                  filled: true,
                  fillColor: tema.surface,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DropdownButtonFormField<String>(
                value: sexo,
                decoration: InputDecoration(
                  labelText: 'Sexo *',
                  filled: true,
                  fillColor: tema.surface,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                items: const [
                  DropdownMenuItem(value: 'Femenino', child: Text('Femenino')),
                  DropdownMenuItem(value: 'Masculino', child: Text('Masculino')),
                ],
                onChanged: (v) {
                  if (v != null) onSexoChanged(v);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: emailCtrl,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            labelText: 'Correo Electrónico (opcional)',
            filled: true,
            fillColor: tema.surface,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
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
                label: const Text('Continuar a Servicios', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
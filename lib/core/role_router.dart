import 'package:flutter/material.dart';
import '../medico/medico_dashboard_screen.dart';
import '../paciente/paciente_dashboard_screen.dart';

class RoleRouter extends StatelessWidget {
  final Map usuario;

  const RoleRouter({super.key, required this.usuario});

  @override
  Widget build(BuildContext context) {
    final rol = (usuario['rol_medico'] ?? '').toString().toLowerCase().trim();
    final esMedico = rol == 'gm_medico' || rol == 'medico' || rol == 'admin';

    if (esMedico) {
      return MedicoDashboardScreen(usuario: usuario);
    }
    return PacienteDashboardScreen(usuario: usuario);
  }
}
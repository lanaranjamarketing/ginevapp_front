import 'package:flutter/material.dart';
import '../core/api_service.dart';
import '../core/theme_service.dart';
import '../core/role_router.dart';
import 'registro_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _identificadorCtrl = TextEditingController();
  final _codigoCtrl = TextEditingController();

  bool _pasoOtp = false;
  bool _cargando = false;
  String _whatsappDestino = '';
  String _whatsappOculto = '';

  Future _solicitarCodigo() async {
    if (_identificadorCtrl.text.trim().isEmpty) {
      _mostrarAlerta('Ingrese su número de WhatsApp o identificación', esError: true);
      return;
    }

    setState(() => _cargando = true);
    final res = await ApiService.enviarOtp(_identificadorCtrl.text);
    setState(() => _cargando = false);

    if (res['status'] == 'success') {
      setState(() {
        _pasoOtp = true;
        _whatsappDestino = (res['whatsapp'] ?? '').toString();
        _whatsappOculto = (res['whatsapp_oculto'] ?? _whatsappDestino).toString();
      });
      _mostrarAlerta(res['mensaje'] ?? 'Código enviado a su WhatsApp');
    } else {
      _mostrarAlerta(res['mensaje'] ?? 'Error al enviar código', esError: true);
    }
  }

  Future _verificarCodigo() async {
    if (_codigoCtrl.text.trim().length < 6) {
      _mostrarAlerta('Ingrese el código de 6 dígitos', esError: true);
      return;
    }

    setState(() => _cargando = true);
    final res = await ApiService.verificarOtp(_whatsappDestino, _codigoCtrl.text);
    setState(() => _cargando = false);

    if (res['status'] == 'success' && res['usuario'] != null) {
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => RoleRouter(usuario: res['usuario'])),
      );
    } else {
      _mostrarAlerta(res['mensaje'] ?? 'Código inválido o expirado', esError: true);
    }
  }

  void _mostrarAlerta(String texto, {bool esError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(texto),
        backgroundColor: esError ? Colors.red.shade700 : AppThemeController.instance.primary,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;

    return Scaffold(
      backgroundColor: tema.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: tema.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: tema.borderSoft),
                  boxShadow: [
                    BoxShadow(
                      color: tema.primaryDark.withValues(alpha: 0.08),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 34,
                      backgroundColor: tema.primary.withValues(alpha: 0.12),
                      child: Icon(Icons.local_florist_rounded, size: 38, color: tema.primary),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'GinevApp',
                      style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: tema.textPrimary),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _pasoOtp
                          ? 'Ingrese el código enviado a $_whatsappOculto'
                          : 'Acceso seguro mediante WhatsApp',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: tema.textSecondary),
                    ),
                    const SizedBox(height: 24),
                    if (!_pasoOtp) ...[
                      TextField(
                        controller: _identificadorCtrl,
                        decoration: InputDecoration(
                          labelText: 'WhatsApp o Cédula / Pasaporte',
                          prefixIcon: Icon(Icons.person_outline, color: tema.primary),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: tema.primary,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: _cargando ? null : _solicitarCodigo,
                          child: _cargando
                              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                              : const Text('Enviar Código por WhatsApp', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ] else ...[
                      TextField(
                        controller: _codigoCtrl,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 22, letterSpacing: 8, fontWeight: FontWeight.bold),
                        decoration: InputDecoration(
                          labelText: 'Código OTP (6 dígitos)',
                          counterText: '',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: tema.primary,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: _cargando ? null : _verificarCodigo,
                          child: _cargando
                              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                              : const Text('Verificar e Ingresar', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextButton(
                        onPressed: _cargando ? null : () => setState(() => _pasoOtp = false),
                        child: Text('Cambiar número o reenviar código', style: TextStyle(color: tema.textSecondary)),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const RegistroScreen()),
                        );
                      },
                      child: Text(
                        '¿No tienes cuenta? Regístrate como Paciente',
                        style: TextStyle(color: tema.primary, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
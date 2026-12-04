import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/api_service.dart';
import '../core/connectivity_service.dart';
import '../core/theme_service.dart';
import '../core/role_router.dart';
import '../publico/registro_medico_screen.dart';
import 'registro_screen.dart';

const List _kPrefijosMundiales = [
  {'id': 'VE', 'bandera': '🇻🇪', 'prefijo': '58'},
  {'id': 'US', 'bandera': '🇺🇸', 'prefijo': '1'},
  {'id': 'CO', 'bandera': '🇨🇴', 'prefijo': '57'},
  {'id': 'ES', 'bandera': '🇪🇸', 'prefijo': '34'},
  {'id': 'CL', 'bandera': '🇨🇱', 'prefijo': '56'},
  {'id': 'AR', 'bandera': '🇦🇷', 'prefijo': '54'},
  {'id': 'PE', 'bandera': '🇵🇪', 'prefijo': '51'},
  {'id': 'EC', 'bandera': '🇪🇨', 'prefijo': '593'},
  {'id': 'MX', 'bandera': '🇲🇽', 'prefijo': '52'},
  {'id': 'PA', 'bandera': '🇵🇦', 'prefijo': '507'},
  {'id': 'BR', 'bandera': '🇧🇷', 'prefijo': '55'},
  {'id': 'UY', 'bandera': '🇺🇾', 'prefijo': '598'},
  {'id': 'PY', 'bandera': '🇵🇾', 'prefijo': '595'},
  {'id': 'BO', 'bandera': '🇧🇴', 'prefijo': '591'},
  {'id': 'CR', 'bandera': '🇨🇷', 'prefijo': '506'},
  {'id': 'DO', 'bandera': '🇩🇴', 'prefijo': '1809'},
  {'id': 'PR', 'bandera': '🇵🇷', 'prefijo': '1787'},
  {'id': 'GT', 'bandera': '🇬🇹', 'prefijo': '502'},
  {'id': 'HN', 'bandera': '🇭🇳', 'prefijo': '504'},
  {'id': 'SV', 'bandera': '🇸🇻', 'prefijo': '503'},
  {'id': 'NI', 'bandera': '🇳🇮', 'prefijo': '505'},
  {'id': 'CU', 'bandera': '🇨🇺', 'prefijo': '53'},
  {'id': 'CA', 'bandera': '🇨🇦', 'prefijo': '1'},
  {'id': 'PT', 'bandera': '🇵🇹', 'prefijo': '351'},
  {'id': 'IT', 'bandera': '🇮🇹', 'prefijo': '39'},
  {'id': 'FR', 'bandera': '🇫🇷', 'prefijo': '33'},
  {'id': 'DE', 'bandera': '🇩🇪', 'prefijo': '49'},
  {'id': 'GB', 'bandera': '🇬🇧', 'prefijo': '44'},
  {'id': 'CH', 'bandera': '🇨🇭', 'prefijo': '41'},
  {'id': 'NL', 'bandera': '🇳🇱', 'prefijo': '31'},
  {'id': 'BE', 'bandera': '🇧🇪', 'prefijo': '32'},
  {'id': 'AT', 'bandera': '🇦🇹', 'prefijo': '43'},
  {'id': 'SE', 'bandera': '🇸🇪', 'prefijo': '46'},
  {'id': 'NO', 'bandera': '🇳🇴', 'prefijo': '47'},
  {'id': 'DK', 'bandera': '🇩🇰', 'prefijo': '45'},
  {'id': 'FI', 'bandera': '🇫🇮', 'prefijo': '358'},
  {'id': 'IE', 'bandera': '🇮🇪', 'prefijo': '353'},
  {'id': 'PL', 'bandera': '🇵🇱', 'prefijo': '48'},
  {'id': 'GR', 'bandera': '🇬🇷', 'prefijo': '30'},
  {'id': 'TR', 'bandera': '🇹🇷', 'prefijo': '90'},
  {'id': 'RU', 'bandera': '🇷🇺', 'prefijo': '7'},
  {'id': 'UA', 'bandera': '🇺🇦', 'prefijo': '380'},
  {'id': 'RO', 'bandera': '🇷🇴', 'prefijo': '40'},
  {'id': 'CZ', 'bandera': '🇨🇿', 'prefijo': '420'},
  {'id': 'HU', 'bandera': '🇭🇺', 'prefijo': '36'},
  {'id': 'HR', 'bandera': '🇭🇷', 'prefijo': '385'},
  {'id': 'BG', 'bandera': '🇧🇬', 'prefijo': '359'},
  {'id': 'RS', 'bandera': '🇷🇸', 'prefijo': '381'},
  {'id': 'AU', 'bandera': '🇦🇺', 'prefijo': '61'},
  {'id': 'NZ', 'bandera': '🇳🇿', 'prefijo': '64'},
  {'id': 'JP', 'bandera': '🇯🇵', 'prefijo': '81'},
  {'id': 'KR', 'bandera': '🇰🇷', 'prefijo': '82'},
  {'id': 'CN', 'bandera': '🇨🇳', 'prefijo': '86'},
  {'id': 'HK', 'bandera': '🇭🇰', 'prefijo': '852'},
  {'id': 'TW', 'bandera': '🇹🇼', 'prefijo': '886'},
  {'id': 'IN', 'bandera': '🇮🇳', 'prefijo': '91'},
  {'id': 'PK', 'bandera': '🇵🇰', 'prefijo': '92'},
  {'id': 'BD', 'bandera': '🇧🇩', 'prefijo': '880'},
  {'id': 'ID', 'bandera': '🇮🇩', 'prefijo': '62'},
  {'id': 'MY', 'bandera': '🇲🇾', 'prefijo': '60'},
  {'id': 'SG', 'bandera': '🇸🇬', 'prefijo': '65'},
  {'id': 'TH', 'bandera': '🇹🇭', 'prefijo': '66'},
  {'id': 'VN', 'bandera': '🇻🇳', 'prefijo': '84'},
  {'id': 'PH', 'bandera': '🇵🇭', 'prefijo': '63'},
  {'id': 'AE', 'bandera': '🇦🇪', 'prefijo': '971'},
  {'id': 'SA', 'bandera': '🇸🇦', 'prefijo': '966'},
  {'id': 'QA', 'bandera': '🇶🇦', 'prefijo': '974'},
  {'id': 'KW', 'bandera': '🇰🇼', 'prefijo': '965'},
  {'id': 'BH', 'bandera': '🇧🇭', 'prefijo': '973'},
  {'id': 'OM', 'bandera': '🇴🇲', 'prefijo': '968'},
  {'id': 'IL', 'bandera': '🇮🇱', 'prefijo': '972'},
  {'id': 'JO', 'bandera': '🇯🇴', 'prefijo': '962'},
  {'id': 'LB', 'bandera': '🇱🇧', 'prefijo': '961'},
  {'id': 'EG', 'bandera': '🇪🇬', 'prefijo': '20'},
  {'id': 'MA', 'bandera': '🇲🇦', 'prefijo': '212'},
  {'id': 'DZ', 'bandera': '🇩🇿', 'prefijo': '213'},
  {'id': 'TN', 'bandera': '🇹🇳', 'prefijo': '216'},
  {'id': 'NG', 'bandera': '🇳🇬', 'prefijo': '234'},
  {'id': 'GH', 'bandera': '🇬🇭', 'prefijo': '233'},
  {'id': 'KE', 'bandera': '🇰🇪', 'prefijo': '254'},
  {'id': 'ZA', 'bandera': '🇿🇦', 'prefijo': '27'},
  {'id': 'ET', 'bandera': '🇪🇹', 'prefijo': '251'},
  {'id': 'TZ', 'bandera': '🇹🇿', 'prefijo': '255'},
  {'id': 'UG', 'bandera': '🇺🇬', 'prefijo': '256'},
  {'id': 'SN', 'bandera': '🇸🇳', 'prefijo': '221'},
  {'id': 'CI', 'bandera': '🇨🇮', 'prefijo': '225'},
  {'id': 'CM', 'bandera': '🇨🇲', 'prefijo': '237'},
  {'id': 'AO', 'bandera': '🇦🇴', 'prefijo': '244'},
  {'id': 'MZ', 'bandera': '🇲🇿', 'prefijo': '258'},
  {'id': 'TT', 'bandera': '🇹🇹', 'prefijo': '1868'},
  {'id': 'JM', 'bandera': '🇯🇲', 'prefijo': '1876'},
  {'id': 'BB', 'bandera': '🇧🇧', 'prefijo': '1246'},
  {'id': 'BS', 'bandera': '🇧🇸', 'prefijo': '1242'},
  {'id': 'AW', 'bandera': '🇦🇼', 'prefijo': '297'},
  {'id': 'CW', 'bandera': '🇨🇼', 'prefijo': '599'},
  {'id': 'BZ', 'bandera': '🇧🇿', 'prefijo': '501'},
  {'id': 'GY', 'bandera': '🇬🇾', 'prefijo': '592'},
  {'id': 'SR', 'bandera': '🇸🇷', 'prefijo': '597'},
  {'id': 'HT', 'bandera': '🇭🇹', 'prefijo': '509'},
];

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _identificadorCtrl = TextEditingController();
  final _codigoCtrl = TextEditingController();

  String _paisWaId = 'VE';
  bool _pasoOtp = false;
  bool _cargando = false;
  String _whatsappDestino = '';
  String _whatsappOculto = '';

  @override
  void initState() {
    super.initState();
    _verificarSesionPersistida();
  }

  Future<void> _verificarSesionPersistida() async {
    final sesion = await ApiService.obtenerUsuarioGuardado();
    if (!mounted || sesion == null) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => RoleRouter(usuario: sesion)),
    );
  }

  @override
  void dispose() {
    _identificadorCtrl.dispose();
    _codigoCtrl.dispose();
    super.dispose();
  }

  String _obtenerPrefijoActual() {
    for (final item in _kPrefijosMundiales) {
      if (item is Map && item['id'] == _paisWaId) {
        return (item['prefijo'] ?? '58').toString();
      }
    }
    return '58';
  }

  String _formatearIdentificadorParaEnvio(String rawInput) {
    final limpio = rawInput.trim();
    if (limpio.isEmpty) return '';

    final contieneLetras = RegExp(r'[A-Za-z]').hasMatch(limpio);
    if (contieneLetras) {
      return limpio.replaceAll(RegExp(r'\s+'), '');
    }

    final prefijo = _obtenerPrefijoActual().replaceAll(RegExp(r'\D+'), '');
    var digitos = limpio.replaceAll(RegExp(r'\D+'), '');
    if (digitos.isEmpty) return '';

    if (digitos.startsWith('0')) {
      digitos = digitos.replaceFirst(RegExp(r'^0+'), '');
      return '$prefijo$digitos';
    }

    if (digitos.startsWith(prefijo) && digitos.length >= prefijo.length + 9) {
      final resto = digitos.substring(prefijo.length).replaceFirst(RegExp(r'^0+'), '');
      return '$prefijo$resto';
    }

    if (digitos.length >= 9) {
      return '$prefijo$digitos';
    }

    return digitos;
  }

  Future<void> _solicitarCodigo() async {
    if (_identificadorCtrl.text.trim().isEmpty) {
      _mostrarAlerta('Ingrese su número de WhatsApp o identificación', esError: true);
      return;
    }

    final identificadorFinal = _formatearIdentificadorParaEnvio(_identificadorCtrl.text);
    if (identificadorFinal.isEmpty) {
      _mostrarAlerta('Ingrese un número o identificación válida', esError: true);
      return;
    }

    final hayRed = kIsWeb ? true : await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed) {
      _mostrarAlerta(
        'Sin conexión a internet. Necesitas red la primera vez para validar tu código OTP por WhatsApp.',
        esError: true,
      );
      return;
    }

    setState(() => _cargando = true);
    final res = await ApiService.enviarOtp(identificadorFinal);
    if (!mounted) return;
    setState(() => _cargando = false);

    if (res is Map && res['status'] == 'success') {
      setState(() {
        _pasoOtp = true;
        _whatsappDestino = (res['whatsapp'] ?? identificadorFinal).toString();
        _whatsappOculto = (res['whatsapp_oculto'] ?? _whatsappDestino).toString();
      });
      _mostrarAlerta(res['mensaje'] ?? 'Código enviado a su WhatsApp');
    } else {
      final msg = (res is Map ? res['mensaje'] : null) ?? 'Error al enviar código';
      _mostrarAlerta(msg.toString(), esError: true);
    }
  }

  Future<void> _verificarCodigo() async {
    if (_codigoCtrl.text.trim().length < 6) {
      _mostrarAlerta('Ingrese el código de 6 dígitos', esError: true);
      return;
    }

    final hayRed = kIsWeb ? true : await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed) {
      _mostrarAlerta(
        'Sin conexión a internet para verificar el código OTP.',
        esError: true,
      );
      return;
    }

    setState(() => _cargando = true);
    final res = await ApiService.verificarOtp(_whatsappDestino, _codigoCtrl.text.trim());
    if (!mounted) return;
    setState(() => _cargando = false);

    if (res is Map && res['status'] == 'success' && res['usuario'] != null) {
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => RoleRouter(usuario: res['usuario'])),
      );
    } else {
      final msg = (res is Map ? res['mensaje'] : null) ?? 'Código inválido o expirado';
      _mostrarAlerta(msg.toString(), esError: true);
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
              constraints: const BoxConstraints(maxWidth: 440),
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
                      radius: 36,
                      backgroundColor: tema.primary,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Image.asset(
                          'assets/icon/Gdegineavppwhite.png',
                          fit: BoxFit.contain,
                        ),
                      ),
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
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 118,
                            child: DropdownButtonFormField<String>(
                              initialValue: _paisWaId,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'País',
                                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 16),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(color: tema.borderSoft),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(color: tema.primary, width: 1.8),
                                ),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              items: _kPrefijosMundiales.map<DropdownMenuItem<String>>((c) {
                                final m = c as Map;
                                return DropdownMenuItem<String>(
                                  value: m['id'].toString(),
                                  child: Text(
                                    '${m['bandera']} +${m['prefijo']}',
                                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                );
                              }).toList(),
                              onChanged: (v) {
                                if (v != null) setState(() => _paisWaId = v);
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _identificadorCtrl,
                              keyboardType: TextInputType.text,
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(RegExp(r'[0-9A-Za-z]')),
                              ],
                              decoration: InputDecoration(
                                labelText: 'WhatsApp o Cédula',
                                hintText: 'Ej: 04141234567',
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(color: tema.borderSoft),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(color: tema.primary, width: 1.8),
                                ),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                            ),
                          ),
                        ],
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
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                )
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
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: tema.borderSoft),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: tema.primary, width: 1.8),
                          ),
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
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                )
                              : const Text('Verificar e Ingresar', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextButton(
                        onPressed: _cargando ? null : () => setState(() => _pasoOtp = false),
                        child: Text('Cambiar número o reenviar código', style: TextStyle(color: tema.textSecondary)),
                      ),
                    ],
                    const SizedBox(height: 14),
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
                    Divider(height: 16, color: tema.borderSoft),
                    TextButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const RegistroMedicoScreen()),
                        );
                      },
                      icon: Icon(Icons.medical_services_outlined, size: 17, color: tema.primaryDark),
                      label: Text(
                        '¿Eres médico y deseas registrarte con nosotros?',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: tema.primaryDark,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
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
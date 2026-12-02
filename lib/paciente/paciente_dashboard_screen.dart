import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/api_service.dart';
import '../core/theme_service.dart';
import '../auth/login_screen.dart';
import 'tabs/ajustes_paciente_tab.dart';
import 'tabs/citas_paciente_tab.dart' as citas_tab;
import 'tabs/servicios_paciente_tab.dart';
import 'tabs/finanzas_paciente_tab.dart';

class PacienteDashboardScreen extends StatefulWidget {
  final Map usuario;

  const PacienteDashboardScreen({super.key, required this.usuario});

  @override
  State<PacienteDashboardScreen> createState() => _PacienteDashboardScreenState();
}

class _PacienteDashboardScreenState extends State<PacienteDashboardScreen> {
  int _indiceTab = 0;
  bool _cargandoProximaCita = false;
  bool _procesandoCheckIn = false;
  Map? _proximaCita;
  late Map _usuarioActual;

  final List _itemsMenu = [
    {'icono': Icons.home_outlined, 'label': 'Home'},
    {'icono': Icons.calendar_today_outlined, 'label': 'Citas'},
    {'icono': Icons.medical_services_outlined, 'label': 'Servicios'},
    {'icono': Icons.biotech_outlined, 'label': 'Resultados'},
    {'icono': Icons.account_balance_wallet_outlined, 'label': 'Finanzas'},
    {'icono': Icons.settings_outlined, 'label': 'Ajustes'},
  ];

  @override
  void initState() {
    super.initState();
    _usuarioActual = Map.from(widget.usuario);
    _cargarPerfilInicial();
    _cargarProximaCita();
  }

  int _resolverPacienteId() {
    final raw = _usuarioActual['user_id'] ??
        _usuarioActual['paciente_id'] ??
        _usuarioActual['id'] ??
        0;
    return int.tryParse(raw.toString()) ?? 0;
  }

  String _resolverUrlCheckInApi() {
    String base = ApiService.baseUrl.trim();
    if (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    if (base.isEmpty || base.contains('localhost')) {
      return 'https://api.ginevapp.com/api/citas/check-in-qr';
    }
    if (base.endsWith('/api')) {
      return '$base/citas/check-in-qr';
    }
    return '$base/api/citas/check-in-qr';
  }

  Future _cargarPerfilInicial() async {
    final pacienteId = _resolverPacienteId();
    if (pacienteId <= 0) return;

    final res = await ApiService.obtenerPerfilPaciente(pacienteId);
    if (!mounted) return;
    if (res is Map && res['status'] == 'success' && res['data'] is Map) {
      setState(() {
        _usuarioActual = {..._usuarioActual, ...res['data']};
      });
    }
  }

  Future _actualizarUsuarioEnSesion(Map actualizado) async {
    final combinado = {..._usuarioActual, ...actualizado};
    setState(() {
      _usuarioActual = combinado;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('usuario', jsonEncode(combinado));
    } catch (_) {}
  }

  Future _cargarProximaCita() async {
    final pacienteId = _resolverPacienteId();
    if (pacienteId <= 0) return;

    setState(() => _cargandoProximaCita = true);
    try {
      final res = await ApiService.obtenerCitasPaciente(pacienteId);
      if (!mounted) return;

      final rawList = (res is Map) ? (res['data'] ?? res['citas']) : null;
      if (res is Map && res['status'] == 'success' && rawList is List) {
        final List citasMap = [];
        for (final item in rawList) {
          if (item is Map) {
            citasMap.add(item);
          }
        }

        final hoyStr = DateTime.now().toIso8601String().split('T').first;
        final List activas = [];
        for (final c in citasMap) {
          final estado = (c['estado_cita'] ?? c['estado'] ?? '')
              .toString()
              .trim()
              .toLowerCase();
          final fecha = (c['fecha_cita'] ?? c['fecha'] ?? '').toString().trim();
          final esCancelada = estado == 'cancelada' || estado == 'cancelled';
          final esCompletada = estado == 'completada' || estado == 'completed';
          if (!esCancelada && !esCompletada && (fecha.isEmpty || fecha.compareTo(hoyStr) >= 0)) {
            activas.add(c);
          }
        }

        activas.sort((a, b) {
          final fa = '${a['fecha_cita'] ?? a['fecha'] ?? ''} ${a['hora_cita'] ?? ''}';
          final fb = '${b['fecha_cita'] ?? b['fecha'] ?? ''} ${b['hora_cita'] ?? ''}';
          return fa.compareTo(fb);
        });

        setState(() {
          _proximaCita = activas.isNotEmpty ? activas.first : null;
          _cargandoProximaCita = false;
        });
        return;
      }
    } catch (_) {}

    if (mounted) {
      setState(() => _cargandoProximaCita = false);
    }
  }

  int _extraerMedicoIdDeQr(String valorCrudo) {
    final limpio = valorCrudo.trim();
    final soloNumero = int.tryParse(limpio);
    if (soloNumero != null && soloNumero > 0) return soloNumero;

    final uri = Uri.tryParse(limpio);
    if (uri != null) {
      final m1 = int.tryParse(uri.queryParameters['medico_id'] ?? '');
      if (m1 != null && m1 > 0) return m1;
      final m2 = int.tryParse(uri.queryParameters['med'] ?? '');
      if (m2 != null && m2 > 0) return m2;
    }

    final reg = RegExp(r'(?:medico_id|med)=(\d+)').firstMatch(limpio);
    if (reg != null) {
      return int.tryParse(reg.group(1) ?? '') ?? 0;
    }
    return 0;
  }

  Future<void> _ejecutarCheckInConMedico(int medicoId) async {
    final pacienteId = _resolverPacienteId();
    if (pacienteId <= 0 || medicoId <= 0) {
      _mostrarAlertaCheckIn(
        exito: false,
        titulo: 'Código QR inválido',
        mensaje: 'No se pudo identificar el consultorio médico en el código escaneado.',
      );
      return;
    }

    setState(() => _procesandoCheckIn = true);
    try {
      final resp = await http.post(
        Uri.parse(_resolverUrlCheckInApi()),
        headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
        body: jsonEncode({
          'medico_id': medicoId,
          'paciente_id': pacienteId,
        }),
      );

      final data = jsonDecode(resp.body);
      if (!mounted) return;

      if (resp.statusCode == 200 && data is Map && data['status'] == 'success') {
        await _cargarProximaCita();
        if (!mounted) return;
        _mostrarAlertaCheckIn(
          exito: true,
          titulo: '¡Llegada Confirmada!',
          mensaje: 'Has ingresado a la sala de espera.',
          turno: int.tryParse((data['numero_turno'] ?? '1').toString()) ?? 1,
          delante: int.tryParse((data['pacientes_delante'] ?? '0').toString()) ?? 0,
          tiempoMin: int.tryParse((data['tiempo_estimado_min'] ?? '0').toString()) ?? 0,
        );
      } else {
        final msg = (data is Map ? data['mensaje'] : null)?.toString() ??
            'No se pudo registrar tu llegada.';
        _mostrarAlertaCheckIn(
          exito: false,
          titulo: 'No se pudo registrar llegada',
          mensaje: msg,
        );
      }
    } catch (e) {
      if (!mounted) return;
      _mostrarAlertaCheckIn(
        exito: false,
        titulo: 'Error de conexión',
        mensaje: 'Verifica tu conexión a internet e intenta nuevamente.',
      );
    } finally {
      if (mounted) setState(() => _procesandoCheckIn = false);
    }
  }

  void _mostrarAlertaCheckIn({
    required bool exito,
    required String titulo,
    required String mensaje,
    int turno = 0,
    int delante = 0,
    int tiempoMin = 0,
  }) {
    final tema = AppThemeController.instance;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: tema.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: exito
                    ? const Color(0xFF10B981).withValues(alpha: 0.14)
                    : tema.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                exito ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                color: exito ? const Color(0xFF10B981) : tema.primary,
                size: 26,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                titulo,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: tema.textPrimary,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: tema.background,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: tema.borderSoft),
              ),
              child: Text(
                mensaje,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: tema.textPrimary),
              ),
            ),
            if (exito) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: tema.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: tema.primary.withValues(alpha: 0.35)),
                ),
                child: Column(
                  children: [
                    Text(
                      'TU TURNO EN SALA DE ESPERA',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: tema.primaryDark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '#$turno',
                      style: TextStyle(
                        fontSize: 42,
                        fontWeight: FontWeight.w900,
                        color: tema.primary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Pacientes delante: $delante  •  Espera est.: $tiempoMin min',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: tema.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: tema.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Entendido', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }

  void _abrirEscanerQr() {
    final tema = AppThemeController.instance;
    final manualCtrl = TextEditingController();
    final scannerCtrl = MobileScannerController(
      detectionSpeed: DetectionSpeed.noDuplicates,
    );
    bool yaDetectado = false;

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: tema.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: tema.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.qr_code_scanner_rounded, color: tema.primary, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Registro de Llegada a Consulta',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: tema.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 360,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Apunta la cámara al código QR ubicado en la recepción del consultorio.',
                    style: TextStyle(fontSize: 13, color: tema.textSecondary),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      height: 230,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        border: Border.all(color: tema.primary, width: 2.5),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          MobileScanner(
                            controller: scannerCtrl,
                            onDetect: (capture) {
                              if (yaDetectado) return;
                              for (final barcode in capture.barcodes) {
                                final raw = barcode.rawValue;
                                if (raw != null && raw.trim().isNotEmpty) {
                                  final medId = _extraerMedicoIdDeQr(raw);
                                  if (medId > 0) {
                                    yaDetectado = true;
                                    scannerCtrl.stop();
                                    Navigator.pop(ctx);
                                    _ejecutarCheckInConMedico(medId);
                                    break;
                                  }
                                }
                              }
                            },
                          ),
                          Container(
                            width: 155,
                            height: 155,
                            decoration: BoxDecoration(
                              border: Border.all(color: tema.primary, width: 2.5),
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Divider(color: tema.borderSoft),
                  const SizedBox(height: 6),
                  Text(
                    '¿Sin cámara disponible? Ingresa el código del consultorio:',
                    style: TextStyle(fontSize: 12, color: tema.textSecondary),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: manualCtrl,
                          decoration: InputDecoration(
                            hintText: 'Ej. 1001 o URL del QR',
                            isDense: true,
                            filled: true,
                            fillColor: tema.background,
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: tema.borderSoft),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: tema.primary, width: 1.8),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: tema.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () {
                          final medId = _extraerMedicoIdDeQr(manualCtrl.text);
                          scannerCtrl.stop();
                          Navigator.pop(ctx);
                          _ejecutarCheckInConMedico(medId);
                        },
                        child: const Text('Anunciar'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(foregroundColor: tema.textSecondary),
              onPressed: () {
                scannerCtrl.stop();
                Navigator.pop(ctx);
              },
              child: const Text('Cerrar'),
            ),
          ],
        );
      },
    ).whenComplete(() {
      scannerCtrl.dispose();
    });
  }

  String _capitalizar(String texto) {
    if (texto.trim().isEmpty) return '';
    return texto
        .trim()
        .split(' ')
        .map((p) => p.isNotEmpty
            ? '${p[0].toUpperCase()}${p.substring(1).toLowerCase()}'
            : '')
        .join(' ');
  }

  String _formatearFecha(String fechaRaw) {
    final limpio = fechaRaw.trim();
    if (limpio.isEmpty) return '';
    final partes = limpio.split('-');
    if (partes.length == 3 && partes[0].length == 4) {
      return '${partes[2].padLeft(2, '0')}/${partes[1].padLeft(2, '0')}/${partes[0]}';
    }
    return limpio;
  }

  Future _cerrarSesion() async {
    await ApiService.cerrarSesion();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  void _mostrarMenuMovil(AppThemeController tema) {
    showModalBottomSheet(
      context: context,
      backgroundColor: tema.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(_itemsMenu.length, (index) {
                final item = _itemsMenu[index] as Map;
                final activo = _indiceTab == index;
                return ListTile(
                  leading: Icon(
                    item['icono'] as IconData,
                    color: activo ? tema.primary : tema.textSecondary,
                  ),
                  title: Text(
                    item['label'].toString(),
                    style: TextStyle(
                      fontWeight: activo ? FontWeight.bold : FontWeight.w500,
                      color: activo ? tema.primary : tema.textPrimary,
                    ),
                  ),
                  trailing: activo
                      ? Icon(Icons.check_circle, color: tema.primary, size: 18)
                      : null,
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() => _indiceTab = index);
                    if (index == 0) _cargarProximaCita();
                  },
                );
              }),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final esEscritorio = MediaQuery.of(context).size.width >= 900;
    final nombre =
        _capitalizar((_usuarioActual['nombre'] ?? 'Paciente').toString());
    final apellido = _capitalizar((_usuarioActual['apellido'] ?? '').toString());
    final sexo = (_usuarioActual['sexo'] ?? '').toString();
    final saludo = sexo == 'Masculino' ? '¡Bienvenido' : '¡Bienvenida';

    return Scaffold(
      backgroundColor: tema.background,
      appBar: esEscritorio
          ? null
          : AppBar(
              backgroundColor: tema.primaryDark,
              foregroundColor: Colors.white,
              title: const Text(
                'GinevApp Paciente',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              actions: [
                IconButton(
                  tooltip: 'Anunciar llegada QR',
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  onPressed: _procesandoCheckIn ? null : _abrirEscanerQr,
                ),
                IconButton(
                  tooltip: 'Módulos',
                  icon: const Icon(Icons.menu),
                  onPressed: () => _mostrarMenuMovil(tema),
                ),
                IconButton(
                  icon: const Icon(Icons.logout),
                  onPressed: _cerrarSesion,
                ),
              ],
            ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: esEscritorio ? 32 : 16,
          vertical: 20,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1280),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _construirBannerPaciente(
                  tema,
                  '$saludo, $nombre $apellido!',
                  esEscritorio,
                ),
                const SizedBox(height: 16),
                if (esEscritorio) ...[
                  _construirTopNavbarWeb(tema),
                  const SizedBox(height: 20),
                ],
                _construirCuerpoPestana(tema),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: esEscritorio
          ? null
          : NavigationBar(
              selectedIndex: _indiceTab < 3 ? _indiceTab : 3,
              backgroundColor: tema.surface,
              indicatorColor: tema.primary.withValues(alpha: 0.15),
              onDestinationSelected: (i) {
                if (i == 3) {
                  _mostrarMenuMovil(tema);
                } else {
                  setState(() => _indiceTab = i);
                  if (i == 0) _cargarProximaCita();
                }
              },
              destinations: [
                NavigationDestination(
                  icon: Icon((_itemsMenu[0] as Map)['icono'] as IconData,
                      color: tema.textSecondary),
                  selectedIcon: Icon((_itemsMenu[0] as Map)['icono'] as IconData,
                      color: tema.primary),
                  label: (_itemsMenu[0] as Map)['label'].toString(),
                ),
                NavigationDestination(
                  icon: Icon((_itemsMenu[1] as Map)['icono'] as IconData,
                      color: tema.textSecondary),
                  selectedIcon: Icon((_itemsMenu[1] as Map)['icono'] as IconData,
                      color: tema.primary),
                  label: (_itemsMenu[1] as Map)['label'].toString(),
                ),
                NavigationDestination(
                  icon: Icon((_itemsMenu[2] as Map)['icono'] as IconData,
                      color: tema.textSecondary),
                  selectedIcon: Icon((_itemsMenu[2] as Map)['icono'] as IconData,
                      color: tema.primary),
                  label: (_itemsMenu[2] as Map)['label'].toString(),
                ),
                NavigationDestination(
                  icon: Icon(Icons.apps_rounded,
                      color: _indiceTab >= 3 ? tema.primary : tema.textSecondary),
                  selectedIcon: Icon(Icons.apps_rounded, color: tema.primary),
                  label: _indiceTab >= 3
                      ? (_itemsMenu[_indiceTab] as Map)['label'].toString()
                      : 'Más',
                ),
              ],
            ),
    );
  }

  Widget _construirCuerpoPestana(AppThemeController tema) {
    if (_indiceTab == 0) {
      return _construirHomeResumenSalud(tema);
    }

    if (_indiceTab == 1) {
      return Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: tema.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: tema.borderSoft),
        ),
        child: citas_tab.CitasPacienteTab(
          usuario: _usuarioActual,
          onSolicitarNuevaCita: () {
            setState(() => _indiceTab = 2);
          },
        ),
      );
    }

    if (_indiceTab == 2) {
      return Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: tema.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: tema.borderSoft),
        ),
        child: ServiciosPacienteTab(
          usuario: _usuarioActual,
          onCitaAgendada: () {
            _cargarProximaCita();
            setState(() => _indiceTab = 1);
          },
        ),
      );
    }

    if (_indiceTab == 4) {
      return FinanzasPacienteTab(usuario: _usuarioActual);
    }

    if (_indiceTab == 5) {
      return Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: tema.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: tema.borderSoft),
        ),
        child: AjustesPacienteTab(
          usuario: _usuarioActual,
          onPerfilActualizado: (actualizado) {
            _actualizarUsuarioEnSesion(actualizado);
          },
        ),
      );
    }

    final item = _itemsMenu[_indiceTab] as Map;
    final tituloModulo = item['label'].toString();
    final iconoModulo = item['icono'] as IconData;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(iconoModulo, color: tema.primary, size: 22),
              const SizedBox(width: 10),
              Text(
                tituloModulo,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                  color: tema.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Módulo "$tituloModulo" listo para conectar su vista detallada.',
            style: TextStyle(fontSize: 14, color: tema.textSecondary),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: tema.primary,
              side: BorderSide(color: tema.borderSoft),
            ),
            onPressed: () => setState(() => _indiceTab = 0),
            icon: const Icon(Icons.arrow_back, size: 16),
            label: const Text('Volver a Home'),
          ),
        ],
      ),
    );
  }

  Widget _construirHomeResumenSalud(AppThemeController tema) {
    final esEscritorio = MediaQuery.of(context).size.width >= 900;
    final ocupacion =
        (_usuarioActual['ocupacion'] ?? _usuarioActual['profesion'] ?? '')
            .toString()
            .trim();
    final peso = (_usuarioActual['peso'] ?? '').toString().trim();
    final estatura = (_usuarioActual['estatura'] ?? '').toString().trim();
    final cedula =
        '${_usuarioActual['tipo_identificacion'] ?? 'V'}-${_usuarioActual['cedula'] ?? ''}';
    final alergias =
        (_usuarioActual['alergias'] ?? _usuarioActual['alergias_severas'] ?? '')
            .toString()
            .trim();

    final pesoEstaturaTexto =
        (peso.isNotEmpty && peso != '0.00') || estatura.isNotEmpty
            ? '${peso.isNotEmpty ? '$peso kg' : '--'} / ${estatura.isNotEmpty ? '$estatura cm' : '--'}'
            : 'Pendiente por completar en perfil';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.health_and_safety_outlined, color: tema.primary, size: 22),
                  const SizedBox(width: 8),
                  Text(
                    'Resumen de Salud',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                      color: tema.textPrimary,
                    ),
                  ),
                ],
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: tema.primary,
                  side: BorderSide(color: tema.primary),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _procesandoCheckIn ? null : _abrirEscanerQr,
                icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                label: Text(_procesandoCheckIn ? 'Registrando...' : 'Escanear QR en Consultorio'),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (esEscritorio)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _construirTarjetaProximaCita(tema)),
                const SizedBox(width: 18),
                Expanded(
                  child: _construirTarjetaDatosClinicos(
                    tema,
                    identificacion: cedula,
                    ocupacion: ocupacion.isNotEmpty ? ocupacion : 'No registrada',
                    pesoEstatura: pesoEstaturaTexto,
                    alergias: alergias.isNotEmpty ? alergias : 'Ninguna registrada',
                  ),
                ),
              ],
            )
          else ...[
            _construirTarjetaProximaCita(tema),
            const SizedBox(height: 14),
            _construirTarjetaDatosClinicos(
              tema,
              identificacion: cedula,
              ocupacion: ocupacion.isNotEmpty ? ocupacion : 'No registrada',
              pesoEstatura: pesoEstaturaTexto,
              alergias: alergias.isNotEmpty ? alergias : 'Ninguna registrada',
            ),
          ],
        ],
      ),
    );
  }

  Widget _construirBannerPaciente(
    AppThemeController tema,
    String titulo,
    bool esEscritorio,
  ) {
    final avatarUrl = (_usuarioActual['avatar_url'] ?? '').toString().trim();
    final inicial = (_usuarioActual['nombre'] ?? 'P').toString().trim().isNotEmpty
        ? (_usuarioActual['nombre'] ?? 'P').toString().trim()[0].toUpperCase()
        : 'P';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border(left: BorderSide(color: tema.primary, width: 6)),
        boxShadow: [
          BoxShadow(
            color: tema.primaryDark.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: tema.primary.withValues(alpha: 0.12),
            backgroundImage: avatarUrl.isNotEmpty ? NetworkImage(avatarUrl) : null,
            child: avatarUrl.isEmpty
                ? Text(
                    inicial,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: tema.primary,
                    ),
                  )
                : null,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: tema.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Tu portal de salud y bienestar centralizado.',
                  style: TextStyle(fontSize: 13, color: tema.textSecondary),
                ),
              ],
            ),
          ),
          if (esEscritorio)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: tema.primary,
                side: BorderSide(color: tema.borderSoft),
              ),
              onPressed: _cerrarSesion,
              icon: const Icon(Icons.logout, size: 18),
              label: const Text('Salir'),
            ),
        ],
      ),
    );
  }

  Widget _construirTopNavbarWeb(AppThemeController tema) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: tema.primaryDark,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: List.generate(_itemsMenu.length, (index) {
          final item = _itemsMenu[index] as Map;
          final activo = _indiceTab == index;
          return InkWell(
            onTap: () {
              setState(() => _indiceTab = index);
              if (index == 0) _cargarProximaCita();
            },
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: activo ? tema.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(item['icono'] as IconData, color: Colors.white, size: 17),
                  const SizedBox(width: 8),
                  Text(
                    item['label'].toString(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _construirTarjetaProximaCita(AppThemeController tema) {
    final cita = _proximaCita;
    final estadoCita = (cita?['estado_cita'] ?? '').toString().trim().toLowerCase();
    final turnoLlegada = int.tryParse((cita?['numero_llegada'] ?? '0').toString()) ?? 0;
    final tipoCita = (cita?['tipo_cita'] ?? '').toString().trim();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Próxima Cita Médica',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: tema.textSecondary,
                ),
              ),
              if (estadoCita == 'en_espera' && turnoLlegada > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: tema.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Turno #$turnoLlegada • En Espera',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: tema.primaryDark,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (_cargandoProximaCita)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: tema.primary,
                ),
              ),
            )
          else if (cita != null) ...[
            Text(
              (cita['procedimiento'] ?? 'Consulta Médica').toString(),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: tema.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Dr(a). ${(cita['medico_nombre'] ?? cita['m_nom'] ?? '')} ${(cita['medico_apellido'] ?? cita['m_ape'] ?? '')}'
                  .trim(),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: tema.primary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${_formatearFecha((cita['fecha_cita'] ?? cita['fecha'] ?? '').toString())} ${cita['hora_cita'] != null && cita['hora_cita'].toString().isNotEmpty ? '• ${cita['hora_cita'].toString().substring(0, cita['hora_cita'].toString().length >= 5 ? 5 : cita['hora_cita'].toString().length)}' : ''}${tipoCita.isNotEmpty ? ' ($tipoCita)' : ''}'
                  .trim(),
              style: TextStyle(fontSize: 12, color: tema.textSecondary),
            ),
          ] else
            Text(
              'No tienes citas programadas próximamente.',
              style: TextStyle(
                fontSize: 14,
                fontStyle: FontStyle.italic,
                color: tema.textSecondary,
              ),
            ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () => setState(() => _indiceTab = 1),
                icon: const Icon(Icons.calendar_month, size: 18),
                label: const Text('Ver Mis Citas'),
              ),
              if (cita != null && estadoCita != 'en_espera')
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: tema.primary,
                    side: BorderSide(color: tema.primary),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: _procesandoCheckIn ? null : _abrirEscanerQr,
                  icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                  label: const Text('Anunciar Llegada (QR)'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _construirTarjetaDatosClinicos(
    AppThemeController tema, {
    required String identificacion,
    required String ocupacion,
    required String pesoEstatura,
    required String alergias,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Datos Clínicos',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: tema.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          _filaDato(tema, 'Identificación:', identificacion),
          const SizedBox(height: 6),
          _filaDato(tema, 'Profesión / Ocupación:', ocupacion),
          const SizedBox(height: 6),
          _filaDato(tema, 'Peso / Estatura:', pesoEstatura),
          const SizedBox(height: 6),
          _filaDato(tema, 'Alergias Severas:', alergias),
        ],
      ),
    );
  }

  Widget _filaDato(AppThemeController tema, String etiqueta, String valor) {
    return RichText(
      text: TextSpan(
        style: TextStyle(fontSize: 14, color: tema.textPrimary),
        children: [
          TextSpan(
            text: '$etiqueta ',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          TextSpan(
            text: valor,
            style: TextStyle(color: tema.textSecondary),
          ),
        ],
      ),
    );
  }
}
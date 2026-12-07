import 'dart:async';
import 'dart:convert';
import 'dart:core';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/api_service.dart';
import '../core/connectivity_service.dart';
import '../core/offline_database_service.dart';
import '../core/offline_sync_service.dart';
import '../core/theme_service.dart';
import '../auth/login_screen.dart';
import 'tabs/ajustes_paciente_tab.dart';
import 'tabs/citas_paciente_tab.dart' as citas_tab;
import 'tabs/servicios_paciente_tab.dart';
import 'tabs/finanzas_paciente_tab.dart';
import 'tabs/modal_registrar_pago.dart';

class PacienteDashboardScreen extends StatefulWidget {
  final Map<dynamic, dynamic> usuario;

  const PacienteDashboardScreen({super.key, required this.usuario});

  @override
  State<PacienteDashboardScreen> createState() => _PacienteDashboardScreenState();
}

class _PacienteDashboardScreenState extends State<PacienteDashboardScreen> {
  int _indiceTab = 0;
  bool _cargandoProximaCita = false;
  bool _procesandoCheckIn = false;
  bool _modoOffline = false;
  Map<dynamic, dynamic>? _proximaCita;
  late Map<dynamic, dynamic> _usuarioActual;
  int _ultimoPendientesSync = 0;

  final List<Map<String, dynamic>> _itemsMenu = [
    {'icono': Icons.home_outlined, 'label': 'Home'},
    {'icono': Icons.calendar_today_outlined, 'label': 'Citas'},
    {'icono': Icons.medical_services_outlined, 'label': 'Servicios'},
    {'icono': Icons.biotech_outlined, 'label': 'Resultados'},
    {'icono': Icons.account_balance_wallet_outlined, 'label': 'Finanzas'},
    {'icono': Icons.settings_outlined, 'label': 'Ajustes'},
  ];

  bool get _estaOnline => kIsWeb || ConnectivityService.instance.isOnline;

  void _onEstadoRedOSyncCambiado() {
    if (!mounted) return;
    if (!kIsWeb) {
      final sync = OfflineSyncService.instance;
      if (!sync.sincronizando && sync.pendientesCount < _ultimoPendientesSync) {
        _ultimoPendientesSync = sync.pendientesCount;
        unawaited(_cargarPerfilInicial());
        unawaited(_cargarProximaCita());
      } else {
        _ultimoPendientesSync = sync.pendientesCount;
      }
    }
    setState(() {
      _modoOffline = !kIsWeb && !ConnectivityService.instance.isOnline;
    });
  }

  @override
  void initState() {
    super.initState();
    _usuarioActual = Map<dynamic, dynamic>.from(widget.usuario);
    if (!kIsWeb) {
      _ultimoPendientesSync = OfflineSyncService.instance.pendientesCount;
      _modoOffline = !ConnectivityService.instance.isOnline;
      ConnectivityService.instance.addListener(_onEstadoRedOSyncCambiado);
      OfflineSyncService.instance.addListener(_onEstadoRedOSyncCambiado);
    }
    _cargarPerfilInicial();
    _cargarProximaCita();
  }

  @override
  void dispose() {
    if (!kIsWeb) {
      ConnectivityService.instance.removeListener(_onEstadoRedOSyncCambiado);
      OfflineSyncService.instance.removeListener(_onEstadoRedOSyncCambiado);
    }
    super.dispose();
  }

  int _resolverPacienteId() {
    final raw = _usuarioActual['user_id'] ??
        _usuarioActual['paciente_id'] ??
        _usuarioActual['id'] ??
        0;
    return int.tryParse(raw.toString()) ?? 0;
  }

  String get _claveCachePerfil => 'perfil_paciente_${_resolverPacienteId()}';
  String get _claveCacheCitas => 'citas_paciente_${_resolverPacienteId()}';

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

  Future<void> _sincronizarAhoraManual() async {
    if (kIsWeb) return;
    final res = await OfflineSyncService.instance.sincronizarTodoPendiente(
      incluirErroresPrevios: true,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text((res['mensaje'] ?? 'Sincronización completada').toString()),
        backgroundColor: res['status'] == 'success'
            ? AppThemeController.instance.primary
            : Colors.orange.shade800,
      ),
    );
    final sincronizados = int.tryParse((res['sincronizados'] ?? '0').toString()) ?? 0;
    if (sincronizados > 0) {
      unawaited(_cargarPerfilInicial());
      unawaited(_cargarProximaCita());
    }
  }

  String _descripcionAmigableOperacionPaciente(String tipo) {
    switch (tipo) {
      case 'modificar_cita_paciente':
        return 'Reprogramación de cita médica';
      case 'cancelar_cita_paciente':
        return 'Cancelación de cita médica';
      case 'agendar_cita_paciente':
        return 'Solicitud de nueva cita';
      case 'actualizar_perfil_paciente':
        return 'Actualización de datos personales/clínicos';
      default:
        return tipo.replaceAll('_', ' ');
    }
  }

  Future<void> _mostrarModalColaSincronizacionPaciente(AppThemeController tema) async {
    if (kIsWeb) return;
    await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return FutureBuilder<List<Map<String, dynamic>>>(
              future: OfflineSyncService.instance
                  .obtenerDetalleColaPendiente()
                  .then((v) => List<Map<String, dynamic>>.from(v)),
              builder: (ctx, snapshot) {
                final items = snapshot.data ?? <Map<String, dynamic>>[];
                final sync = OfflineSyncService.instance;
                final online = _estaOnline;

                return AlertDialog(
                  backgroundColor: tema.surface,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  title: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: (online ? tema.primary : Colors.orange.shade700)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          online ? Icons.cloud_sync_rounded : Icons.wifi_off_rounded,
                          color: online ? tema.primary : Colors.orange.shade800,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Estado de Sincronización',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: tema.textPrimary,
                              ),
                            ),
                            Text(
                              online
                                  ? 'Conectado • ${items.length} cambio(s) en cola'
                                  : 'Sin conexión • ${items.length} cambio(s) guardado(s) en el teléfono',
                              style: TextStyle(fontSize: 12, color: tema.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: Icon(Icons.close, color: tema.textSecondary),
                      ),
                    ],
                  ),
                  content: SizedBox(
                    width: 480,
                    child: snapshot.connectionState == ConnectionState.waiting
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 28),
                            child: Center(child: CircularProgressIndicator()),
                          )
                        : items.isEmpty
                            ? Container(
                                padding: const EdgeInsets.all(18),
                                decoration: BoxDecoration(
                                  color: Colors.green.shade50,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.green.shade200),
                                ),
                                child: Row(
                                  children: [
                                    Icon(Icons.check_circle_rounded,
                                        color: Colors.green.shade700, size: 22),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        'Todos tus datos y citas están sincronizados correctamente.',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.green.shade900,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : ConstrainedBox(
                                constraints: const BoxConstraints(maxHeight: 320),
                                child: ListView.separated(
                                  shrinkWrap: true,
                                  itemCount: items.length,
                                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                                  itemBuilder: (_, i) {
                                    final op = items[i] is Map
                                        ? items[i] as Map
                                        : <String, dynamic>{};
                                    final tabla =
                                        (op['tabla'] ?? 'cola_acciones_offline').toString();
                                    final idOp =
                                        int.tryParse((op['id'] ?? '0').toString()) ?? 0;
                                    final tituloRaw = (op['titulo'] ?? '').toString();
                                    final titulo =
                                        _descripcionAmigableOperacionPaciente(tituloRaw);
                                    final estatus =
                                        (op['estatus'] ?? 'pendiente_sync').toString();
                                    final err =
                                        (op['mensaje_error'] ?? '').toString().trim();
                                    final fecha = (op['fecha_creacion'] ?? '').toString();
                                    final esError =
                                        estatus == 'error' || estatus == 'conflicto';

                                    return Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: tema.background,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: esError
                                              ? Colors.red.shade300
                                              : tema.borderSoft,
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Icon(
                                                esError
                                                    ? Icons.error_outline_rounded
                                                    : Icons.schedule_send_rounded,
                                                size: 18,
                                                color: esError
                                                    ? Colors.red.shade700
                                                    : tema.primary,
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  titulo,
                                                  style: TextStyle(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.bold,
                                                    color: tema.textPrimary,
                                                  ),
                                                ),
                                              ),
                                              Container(
                                                padding: const EdgeInsets.symmetric(
                                                    horizontal: 8, vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: esError
                                                      ? Colors.red.shade50
                                                      : Colors.amber.shade50,
                                                  borderRadius: BorderRadius.circular(8),
                                                ),
                                                child: Text(
                                                  estatus == 'conflicto'
                                                      ? 'Conflicto'
                                                      : (esError
                                                          ? 'Error de envío'
                                                          : 'Pendiente'),
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.bold,
                                                    color: esError
                                                        ? Colors.red.shade800
                                                        : Colors.amber.shade900,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (fecha.isNotEmpty) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              'Guardado: ${fecha.replaceFirst('T', ' ').split('.').first}',
                                              style: TextStyle(
                                                  fontSize: 11.5,
                                                  color: tema.textSecondary),
                                            ),
                                          ],
                                          if (err.isNotEmpty) ...[
                                            const SizedBox(height: 6),
                                            Text(
                                              'Detalle: $err',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: Colors.red.shade800,
                                              ),
                                            ),
                                          ],
                                          const SizedBox(height: 6),
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.end,
                                            children: [
                                              TextButton.icon(
                                                style: TextButton.styleFrom(
                                                  foregroundColor: Colors.red.shade700,
                                                  visualDensity: VisualDensity.compact,
                                                ),
                                                onPressed: idOp <= 0
                                                    ? null
                                                    : () async {
                                                        await OfflineSyncService.instance
                                                            .descartarItemCola(
                                                          tabla: tabla,
                                                          id: idOp,
                                                        );
                                                        setModalState(() {});
                                                        if (mounted) setState(() {});
                                                      },
                                                icon: const Icon(Icons.delete_outline,
                                                    size: 16),
                                                label: const Text('Descartar',
                                                    style: TextStyle(fontSize: 12)),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cerrar'),
                    ),
                    if (items.isNotEmpty)
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: tema.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: (!online || sync.sincronizando)
                            ? null
                            : () async {
                                await _sincronizarAhoraManual();
                                setModalState(() {});
                              },
                        icon: const Icon(Icons.sync_rounded, size: 17),
                        label: Text(
                          sync.sincronizando
                              ? 'Sincronizando...'
                              : 'Sincronizar ahora',
                        ),
                      ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _construirChipEstadoOfflineYSync(AppThemeController tema) {
    if (kIsWeb) return const SizedBox.shrink();

    final sync = OfflineSyncService.instance;
    final online = _estaOnline;
    final errores = sync.erroresCount;
    final pendientes = sync.pendientesCount + errores;
    final sincronizando = sync.sincronizando;

    if (online && pendientes == 0 && !sincronizando) {
      return InkWell(
        onTap: () => _mostrarModalColaSincronizacionPaciente(tema),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.green.shade50,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.green.shade300),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_done_rounded, size: 15, color: Colors.green.shade700),
              const SizedBox(width: 5),
              Text(
                'En línea',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: Colors.green.shade800,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final Color bg = errores > 0
        ? Colors.red.shade50
        : (!online ? Colors.orange.shade50 : Colors.blue.shade50);
    final Color border = errores > 0
        ? Colors.red.shade300
        : (!online ? Colors.orange.shade300 : Colors.blue.shade300);
    final Color fg = errores > 0
        ? Colors.red.shade900
        : (!online ? Colors.orange.shade900 : Colors.blue.shade900);

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        InkWell(
          onTap: () => _mostrarModalColaSincronizacionPaciente(tema),
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (sincronizando)
                  SizedBox(
                    width: 13,
                    height: 13,
                    child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                  )
                else
                  Icon(
                    errores > 0
                        ? Icons.warning_amber_rounded
                        : (!online ? Icons.wifi_off_rounded : Icons.cloud_sync_rounded),
                    size: 15,
                    color: fg,
                  ),
                const SizedBox(width: 6),
                Text(
                  sincronizando
                      ? 'Sincronizando...'
                      : (!online
                          ? (pendientes > 0
                              ? 'Sin conexión ($pendientes pend.)'
                              : 'Sin conexión')
                          : '$pendientes pendiente(s)'),
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: fg),
                ),
              ],
            ),
          ),
        ),
        if (online && pendientes > 0 && !sincronizando)
          InkWell(
            onTap: _sincronizarAhoraManual,
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: tema.primary,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.sync_rounded, size: 14, color: Colors.white),
                  SizedBox(width: 4),
                  Text(
                    'Sincronizar ahora',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _cargarPerfilInicial() async {
    final pacienteId = _resolverPacienteId();
    if (pacienteId <= 0) return;

    if (!kIsWeb) {
      try {
        final snap = await OfflineDatabaseService.instance.obtenerSnapshotPorClave(
          tabla: 'cache_citas',
          columnaClave: 'clave',
          valorClave: _claveCachePerfil,
        );
        if (snap != null && snap['datos_json'] != null && mounted) {
          final dec = jsonDecode(snap['datos_json'].toString());
          if (dec is Map) {
            setState(() {
              _usuarioActual = {..._usuarioActual, ...dec};
            });
          }
        }
      } catch (_) {}
    }

    final hayRed = kIsWeb ? true : await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed) {
      if (!mounted) return;
      setState(() => _modoOffline = !kIsWeb);
      return;
    }

    final res = await ApiService.obtenerPerfilPaciente(pacienteId);
    if (!mounted) return;
    if (res is Map && res['status'] == 'success' && res['data'] is Map) {
      final combinado = {..._usuarioActual, ...res['data']};
      setState(() {
        _usuarioActual = combinado;
        _modoOffline = false;
      });
      await _persistirUsuarioLocal(combinado);
    }
  }

  Future<void> _persistirUsuarioLocal(Map<dynamic, dynamic> combinado) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('usuario', jsonEncode(combinado));
    } catch (_) {}

    if (!kIsWeb) {
      final pid = _resolverPacienteId();
      if (pid > 0) {
        try {
          await OfflineDatabaseService.instance.guardarSnapshotGenerico(
            tabla: 'cache_citas',
            registro: {
              'clave': _claveCachePerfil,
              'usuario_id': pid,
              'rol': 'paciente_perfil',
              'datos_json': jsonEncode(combinado),
              'ultima_actualizacion': DateTime.now().toIso8601String(),
            },
          );
        } catch (_) {}
      }
    }
  }

  Future<void> _actualizarUsuarioEnSesion(Map<dynamic, dynamic> actualizado) async {
    final combinado = {..._usuarioActual, ...actualizado};
    setState(() {
      _usuarioActual = combinado;
    });
    await _persistirUsuarioLocal(combinado);
  }

  void _procesarListaCitasYActualizarProxima(List<dynamic> rawList) {
    final citasMap = <Map<String, dynamic>>[];
    for (final item in rawList) {
      if (item is Map) {
        citasMap.add(Map<String, dynamic>.from(item));  
      }
    }

    final hoyStr = DateTime.now().toIso8601String().split('T').first;
    final activas = <Map<String, dynamic>>[];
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

    activas.sort((ma, mb) {
      final fa = '${ma['fecha_cita'] ?? ma['fecha'] ?? ''} ${ma['hora_cita'] ?? ''}';
      final fb = '${mb['fecha_cita'] ?? mb['fecha'] ?? ''} ${mb['hora_cita'] ?? ''}';
      return fa.compareTo(fb);
    });

    setState(() {
      _proximaCita = activas.isNotEmpty ? activas.first : null;
      _cargandoProximaCita = false;
    });
  }

  Future<void> _cargarProximaCita() async {
    final pacienteId = _resolverPacienteId();
    if (pacienteId <= 0) return;

    if (_proximaCita == null) {
      setState(() => _cargandoProximaCita = true);
    }

    if (!kIsWeb) {
      try {
        final snap = await OfflineDatabaseService.instance.obtenerSnapshotPorClave(
          tabla: 'cache_citas',
          columnaClave: 'clave',
          valorClave: _claveCacheCitas,
        );
        if (snap != null && snap['datos_json'] != null && mounted) {
          final dec = jsonDecode(snap['datos_json'].toString());
          if (dec is List<dynamic>) {
            _procesarListaCitasYActualizarProxima(dec);
          }
        }
      } catch (_) {}
    }

    final hayRed = kIsWeb ? true : await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed) {
      if (!mounted) return;
      setState(() {
        _modoOffline = !kIsWeb;
        _cargandoProximaCita = false;
      });
      return;
    }

    try {
      final res = await ApiService.obtenerCitasPaciente(pacienteId);
      if (!mounted) return;

      final rawList = (res is Map) ? (res['data'] ?? res['citas']) : null;
      if (res is Map && res['status'] == 'success' && rawList is List<dynamic>) {
        if (!kIsWeb) {
          try {
            await OfflineDatabaseService.instance.guardarSnapshotGenerico(
              tabla: 'cache_citas',
              registro: {
                'clave': _claveCacheCitas,
                'usuario_id': pacienteId,
                'rol': 'paciente_citas',
                'datos_json': jsonEncode(rawList),
                'ultima_actualizacion': DateTime.now().toIso8601String(),
              },
            );
          } catch (_) {}
        }
        setState(() => _modoOffline = false);
        _procesarListaCitasYActualizarProxima(rawList);
        return;
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        _modoOffline = !kIsWeb;
        _cargandoProximaCita = false;
      });
    }
  }

  bool _esCitaFinanciada(Map<dynamic, dynamic> cita) {
    if (cita['es_financiada'] == 1 ||
        cita['es_financiada'] == true ||
        cita['es_financiada']?.toString() == '1') {
      return true;
    }
    if (cita['es_financiado'] == 1 ||
        cita['es_financiado'] == true ||
        cita['es_financiado']?.toString() == '1') {
      return true;
    }
    final montoFin =
        double.tryParse((cita['monto_financiado_usd'] ?? 0).toString()) ?? 0.0;
    if (montoFin > 0.009) return true;
    final cuotas = int.tryParse((cita['cuotas_semanales'] ?? 0).toString()) ?? 0;
    if (cuotas > 0) return true;
    final cuotasLista = cita['cuotas'];
    if (cuotasLista is List<dynamic> && cuotasLista.isNotEmpty) return true;
    return false;
  }

  String _resolverEstatusPagoCita(Map<dynamic, dynamic> cita) {
    final raw = (cita['estatus_pago'] ?? cita['estado_pago'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    if (raw == 'pagado' || raw == 'pagada' || raw == 'aprobado') return 'pagado';
    if (raw == 'por_verificar' ||
        raw == 'en_verificacion' ||
        raw == 'verificando') {
      return 'por_verificar';
    }
    if (raw == 'rechazado' || raw == 'rechazada') return 'rechazado';
    return 'pendiente';
  }

  bool _puedePrepagarCita(Map<dynamic, dynamic> cita) {
    final estatusPago = _resolverEstatusPagoCita(cita);
    if (estatusPago == 'pagado' || estatusPago == 'por_verificar') {
      return false;
    }
    if (cita.containsKey('puede_prepagar') && cita['puede_prepagar'] != null) {
      final flag = cita['puede_prepagar'];
      if (flag == true ||
          flag == 1 ||
          flag.toString() == '1' ||
          flag.toString().toLowerCase() == 'true') {
        return true;
      }
      if (flag == false ||
          flag == 0 ||
          flag.toString() == '0' ||
          flag.toString().toLowerCase() == 'false') {
        return false;
      }
    }
    if (_esCitaFinanciada(cita)) return false;
    final monto = double.tryParse(
          (cita['total_usd'] ?? cita['precio'] ?? cita['monto_usd'] ?? 0).toString(),
        ) ??
        0.0;
    return monto > 0.009;
  }

  Widget? _construirBadgePagoProximaCita(Map<dynamic, dynamic> cita) {
    final estatus = _resolverEstatusPagoCita(cita);
    if (estatus == 'pendiente' && !_puedePrepagarCita(cita)) {
      return null;
    }

    late Color bg;
    late Color fg;
    late IconData icono;
    late String etiqueta;

    switch (estatus) {
      case 'pagado':
        bg = const Color(0xFFD1FAE5);
        fg = const Color(0xFF065F46);
        icono = Icons.check_circle_outline_rounded;
        etiqueta = 'Pagado';
        break;
      case 'por_verificar':
        bg = const Color(0xFFFEF3C7);
        fg = const Color(0xFF92400E);
        icono = Icons.hourglass_top_rounded;
        etiqueta = 'Pago en verificación';
        break;
      case 'rechazado':
        bg = const Color(0xFFFEE2E2);
        fg = const Color(0xFF991B1B);
        icono = Icons.error_outline_rounded;
        etiqueta = 'Pago rechazado';
        break;
      default:
        bg = const Color(0xFFF1F5F9);
        fg = const Color(0xFF475569);
        icono = Icons.schedule_rounded;
        etiqueta = 'Pago pendiente';
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icono, size: 13, color: fg),
          const SizedBox(width: 4),
          Text(
            etiqueta,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  String _fmtIso(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  Future<void> _abrirModalPrepagoProximaCita(Map<dynamic, dynamic> cita) async {
    if (_modoOffline || !_estaOnline) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Necesitas conexión a internet para reportar el prepago de tu cita.'),
        ),
      );
      return;
    }

    final pacienteId = _resolverPacienteId();
    if (pacienteId <= 0) return;

    final citaId = int.tryParse((cita['id'] ?? cita['cita_id'] ?? 0).toString()) ?? 0;
    final cuentaCobrarId = int.tryParse(
          (cita['cuenta_cobrar_id'] ?? cita['cuenta_id'] ?? 0).toString(),
        ) ??
        0;
    final montoTotal = double.tryParse(
          (cita['total_usd'] ?? cita['precio'] ?? cita['monto_usd'] ?? 0).toString(),
        ) ??
        0.0;
    final tasaBcv = double.tryParse((cita['tasa_bcv'] ?? 0).toString()) ?? 0.0;
    final fechaFmt = _formatearFecha((cita['fecha_cita'] ?? cita['fecha'] ?? '').toString());
    final procTxt = (cita['procedimiento'] ?? 'Consulta Médica').toString();
    final medNombre =
        'Dr(a). ${(cita['medico_nombre'] ?? cita['m_nom'] ?? '')} ${(cita['medico_apellido'] ?? cita['m_ape'] ?? '')}'
            .trim();

    final cuentaPrepago = <String, dynamic>{
      'id': cuentaCobrarId,
      'cuenta_id': cuentaCobrarId,
      'cita_id': citaId,
      'es_prepago_cita': true,
      'medico_nombre': medNombre,
      'descripcion': 'Prepago de cita ($fechaFmt) · $procTxt',
      'cantidad_cuotas': 1,
      'cuotas_semanales': 1,
      'monto_total_usd': montoTotal,
      'monto_cuota_usd': montoTotal,
      'saldo_pendiente_usd': montoTotal,
      'tasa_bcv': tasaBcv,
      if (cita['metodos_cobro_medico'] != null)
        'metodos_cobro_medico': cita['metodos_cobro_medico'],
    };

    await ModalRegistrarPago.mostrar(
      context,
      cuenta: cuentaPrepago,
      pacienteId: pacienteId,
      tasaBcvFallback: tasaBcv > 1.0 ? tasaBcv : 1.0,
      cuotaPreseleccionada: 1,
      fmtFechaDdMmYyyy: (raw) => _formatearFecha(raw.toString()),
      fmtFechaIso: (dt) => _fmtIso(dt),
      onPagoEnviado: () {
        _cargarProximaCita();
      },
    );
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

    final hayRed = kIsWeb ? true : await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed) {
      _mostrarAlertaCheckIn(
        exito: false,
        titulo: 'Sin conexión a internet',
        mensaje: 'Para anunciar tu llegada a sala de espera necesitas conexión Wi-Fi o datos móviles.',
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
    } catch (_) {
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

  Future<void> _cerrarSesion() async {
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
              children: List<Widget>.generate(_itemsMenu.length, (index) {
                final item = _itemsMenu[index];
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
                if (!kIsWeb)
                  IconButton(
                    tooltip: 'Estado de sincronización',
                    icon: Icon(
                      _estaOnline ? Icons.cloud_sync_outlined : Icons.wifi_off_rounded,
                    ),
                    onPressed: () => _mostrarModalColaSincronizacionPaciente(tema),
                  ),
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
                if (!kIsWeb && _modoOffline) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.amber.shade300),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.cloud_off_rounded,
                            size: 18, color: Colors.amber.shade900),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Modo sin conexión · Mostrando tu información de salud guardada en el dispositivo.',
                            style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.amber.shade900),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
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
                  icon: Icon(_itemsMenu[0]['icono'] as IconData,
                      color: tema.textSecondary),
                  selectedIcon: Icon(_itemsMenu[0]['icono'] as IconData,
                      color: tema.primary),
                  label: _itemsMenu[0]['label'].toString(),
                ),
                NavigationDestination(
                  icon: Icon(_itemsMenu[1]['icono'] as IconData,
                      color: tema.textSecondary),
                  selectedIcon: Icon(_itemsMenu[1]['icono'] as IconData,
                      color: tema.primary),
                  label: _itemsMenu[1]['label'].toString(),
                ),
                NavigationDestination(
                  icon: Icon(_itemsMenu[2]['icono'] as IconData,
                      color: tema.textSecondary),
                  selectedIcon: Icon(_itemsMenu[2]['icono'] as IconData,
                      color: tema.primary),
                  label: _itemsMenu[2]['label'].toString(),
                ),
                NavigationDestination(
                  icon: Icon(Icons.apps_rounded,
                      color: _indiceTab >= 3 ? tema.primary : tema.textSecondary),
                  selectedIcon: Icon(Icons.apps_rounded, color: tema.primary),
                  label: _indiceTab >= 3
                      ? _itemsMenu[_indiceTab]['label'].toString()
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

    final item = _itemsMenu[_indiceTab];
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
                label: Text(
                    _procesandoCheckIn ? 'Registrando...' : 'Escanear QR en Consultorio'),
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
                if (!esEscritorio && !kIsWeb) ...[
                  const SizedBox(height: 8),
                  _construirChipEstadoOfflineYSync(tema),
                ],
              ],
            ),
          ),
          if (!kIsWeb && esEscritorio) ...[
            _construirChipEstadoOfflineYSync(tema),
            const SizedBox(width: 10),
          ],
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
        children: List<Widget>.generate(_itemsMenu.length, (index) {
          final item = _itemsMenu[index];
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
    final montoTotal = cita != null
        ? (double.tryParse(
                (cita['total_usd'] ?? cita['precio'] ?? cita['monto_usd'] ?? 0)
                    .toString(),
              ) ??
            0.0)
        : 0.0;
    final puedePrepagar = cita != null && _puedePrepagarCita(cita);
    final badgePago = cita != null ? _construirBadgePagoProximaCita(cita) : null;
    final estatusPago = cita != null ? _resolverEstatusPagoCita(cita) : 'pendiente';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: estatusPago == 'pagado' ? const Color(0xFF10B981) : tema.borderSoft,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(
                'Próxima Cita Médica',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: tema.textSecondary,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (badgePago != null) ...[
                    badgePago,
                    if (estadoCita == 'en_espera' && turnoLlegada > 0)
                      const SizedBox(width: 6),
                  ],
                  if (estadoCita == 'en_espera' && turnoLlegada > 0)
                    Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    (cita['procedimiento'] ?? 'Consulta Médica').toString(),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: tema.textPrimary,
                    ),
                  ),
                ),
                if (montoTotal > 0) ...[
                  const SizedBox(width: 8),
                  Text(
                    '\$${montoTotal.toStringAsFixed(2)}',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: tema.primary,
                    ),
                  ),
                ],
              ],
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
              if (puedePrepagar)
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () => _abrirModalPrepagoProximaCita(cita),
                  icon: const Icon(Icons.payments_outlined, size: 18),
                  label: Text(
                    estatusPago == 'rechazado' ? 'Reintentar Pago' : 'Prepagar Cita',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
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
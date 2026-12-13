import 'dart:async';
import 'package:flutter/material.dart';
import '../core/api_service.dart';
import '../core/theme_service.dart';
import '../auth/login_screen.dart';
import 'tabs/notificaciones_master_tab.dart';
import 'tabs/medicos_master_tab.dart';
import 'tabs/pacientes_master_tab.dart';
import 'tabs/apariencia_master_tab.dart';
import 'tabs/planes_master_tab.dart';
import 'tabs/finanzas_master_tab.dart';
import 'tabs/ajustes_master_tab.dart';

class MasterDashboardScreen extends StatefulWidget {
  final Map usuario;

  const MasterDashboardScreen({super.key, required this.usuario});

  @override
  State<MasterDashboardScreen> createState() => _MasterDashboardScreenState();
}

class _MasterDashboardScreenState extends State<MasterDashboardScreen> {
  int _indiceTab = 0;
  String _tasaBcvTexto = 'Cargando...';
  late DateTime _ahora;
  Timer? _relojTimer;
  late Map _usuarioActual;

  bool _cargandoHome = false;
  int _totalMedicosCount = 0;
  int _medicosPendientesCount = 0;
  int _totalPacientesGlobalCount = 0;
  int _citasHoyGlobalCount = 0;
  double _ingresosPlataformaMes = 0.0;
  final List _solicitudesMedicos = [];

  final List _itemsMenu = [
    {'icono': Icons.dashboard_outlined, 'label': 'Home'},
    {'icono': Icons.medical_services_outlined, 'label': 'Médicos'},
    {'icono': Icons.people_outline, 'label': 'Pacientes'},
    {'icono': Icons.card_membership_outlined, 'label': 'Planes'},
    {'icono': Icons.account_balance_wallet_outlined, 'label': 'Finanzas'},
    {'icono': Icons.mark_email_read_outlined, 'label': 'Notificaciones'},
    {'icono': Icons.palette_outlined, 'label': 'Apariencia'},
    {'icono': Icons.settings_outlined, 'label': 'Ajustes'},
  ];

  int get _masterId {
    final uid = int.tryParse((_usuarioActual['user_id'] ?? '0').toString()) ?? 0;
    if (uid > 0) return uid;
    return int.tryParse((_usuarioActual['id'] ?? '0').toString()) ?? 0;
  }

  @override
  void initState() {
    super.initState();
    _usuarioActual = Map.from(widget.usuario);
    _ahora = DateTime.now();
    _relojTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && _indiceTab == 0) {
        setState(() => _ahora = DateTime.now());
      } else {
        _ahora = DateTime.now();
      }
    });
    _cargarTasaBcv();
    _cargarDatosGlobalesHome();
  }

  @override
  void dispose() {
    _relojTimer?.cancel();
    super.dispose();
  }

  void _seleccionarTab(int nuevoIndice) {
    setState(() {
      _indiceTab = nuevoIndice;
    });
    if (nuevoIndice == 0) {
      _cargarDatosGlobalesHome();
    }
  }

  Future _cargarTasaBcv() async {
    final res = await ApiService.obtenerCatalogos();
    if (!mounted) return;
    setState(() {
      if (res is Map && res['status'] == 'success') {
        final data = res['data'] is Map ? res['data'] : res;
        final tasa = data['tasa_bcv'] ?? data['tasa_usd'] ?? data['ultima_tasa'];
        if (tasa != null) {
          final raw = tasa is Map ? (tasa['tasa_usd'] ?? tasa['valor'] ?? '') : tasa.toString();
          final numero = double.tryParse(raw.toString());
          if (numero != null && numero > 0) {
            _tasaBcvTexto = 'Bs. ${numero.toStringAsFixed(2).replaceAll('.', ',')}';
          } else {
            _tasaBcvTexto = 'Sin registro';
          }
        } else {
          _tasaBcvTexto = 'Sin registro';
        }
      } else {
        _tasaBcvTexto = 'Sin conexión';
      }
    });
  }

  Future _cargarDatosGlobalesHome() async {
    if (_masterId <= 0) return;
    setState(() => _cargandoHome = true);
    final res = await ApiService.obtenerResumenMaster(_masterId);
    if (!mounted) return;
    if (res is Map && res['status'] == 'success' && res['kpis'] is Map) {
      final kpis = res['kpis'] as Map;
      setState(() {
        _totalMedicosCount = int.tryParse((kpis['medicos'] ?? '0').toString()) ?? 0;
        _medicosPendientesCount = int.tryParse((kpis['pendientes_aprobacion'] ?? '0').toString()) ?? 0;
        _totalPacientesGlobalCount = int.tryParse((kpis['pacientes'] ?? '0').toString()) ?? 0;
        _citasHoyGlobalCount = int.tryParse((kpis['total_citas'] ?? '0').toString()) ?? 0;
        _ingresosPlataformaMes = double.tryParse((kpis['ingresos_planes_usd'] ?? '0').toString()) ?? 0.0;
        _cargandoHome = false;
      });
    } else {
      setState(() => _cargandoHome = false);
    }
  }

  String _capitalizar(String texto) {
    if (texto.trim().isEmpty) return '';
    return texto
        .trim()
        .split(' ')
        .map((p) => p.isNotEmpty ? '${p[0].toUpperCase()}${p.substring(1).toLowerCase()}' : '')
        .join(' ');
  }

  String get _fechaYHoraTexto {
    const dias = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];
    const meses = [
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
      'Diciembre'
    ];

    final diaSemana = dias[_ahora.weekday - 1];
    final mes = meses[_ahora.month - 1];

    int hora12 = _ahora.hour % 12;
    if (hora12 == 0) hora12 = 12;
    final minutos = _ahora.minute.toString().padLeft(2, '0');
    final periodo = _ahora.hour >= 12 ? 'pm' : 'am';

    return '$diaSemana, ${_ahora.day} de $mes • $hora12:$minutos $periodo';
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
                final item = _itemsMenu[index];
                final activo = _indiceTab == index;
                return ListTile(
                  leading: Icon(
                    item['icono'] as IconData,
                    color: activo ? tema.primary : tema.textSecondary,
                  ),
                  title: Text(
                    item['label'] as String,
                    style: TextStyle(
                      fontWeight: activo ? FontWeight.bold : FontWeight.w500,
                      color: activo ? tema.primary : tema.textPrimary,
                    ),
                  ),
                  trailing: activo ? Icon(Icons.check_circle, color: tema.primary, size: 18) : null,
                  onTap: () {
                    Navigator.pop(ctx);
                    _seleccionarTab(index);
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
    final nombre = _capitalizar((_usuarioActual['nombre'] ?? 'Master').toString());
    final apellido = _capitalizar((_usuarioActual['apellido'] ?? 'Admin').toString());
    final avatarUrl = (_usuarioActual['avatar_url'] ?? _usuarioActual['avatarUrl'] ?? '').toString().trim();

    return Scaffold(
      backgroundColor: tema.background,
      appBar: esEscritorio
          ? null
          : AppBar(
              backgroundColor: tema.primaryDark,
              foregroundColor: Colors.white,
              title: const Text('GinevApp Master', style: TextStyle(fontWeight: FontWeight.bold)),
              actions: [
                IconButton(
                  icon: const Icon(Icons.menu),
                  tooltip: 'Módulos',
                  onPressed: () => _mostrarMenuMovil(tema),
                ),
                IconButton(
                  icon: const Icon(Icons.logout),
                  tooltip: 'Cerrar sesión',
                  onPressed: _cerrarSesion,
                ),
              ],
            ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: esEscritorio ? 32 : 16, vertical: 20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1320),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _construirBannerMaster(
                  tema,
                  '¡Bienvenido, $nombre $apellido!',
                  avatarUrl,
                  esEscritorio,
                ),
                const SizedBox(height: 16),
                if (esEscritorio) ...[
                  _construirTopNavbarWeb(tema),
                  const SizedBox(height: 22),
                ],
                _construirContenidoTab(tema, esEscritorio),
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
                  _seleccionarTab(i);
                }
              },
              destinations: [
                NavigationDestination(
                  icon: Icon(_itemsMenu[0]['icono'] as IconData, color: tema.textSecondary),
                  selectedIcon: Icon(_itemsMenu[0]['icono'] as IconData, color: tema.primary),
                  label: _itemsMenu[0]['label'] as String,
                ),
                NavigationDestination(
                  icon: Icon(_itemsMenu[1]['icono'] as IconData, color: tema.textSecondary),
                  selectedIcon: Icon(_itemsMenu[1]['icono'] as IconData, color: tema.primary),
                  label: _itemsMenu[1]['label'] as String,
                ),
                NavigationDestination(
                  icon: Icon(_itemsMenu[2]['icono'] as IconData, color: tema.textSecondary),
                  selectedIcon: Icon(_itemsMenu[2]['icono'] as IconData, color: tema.primary),
                  label: _itemsMenu[2]['label'] as String,
                ),
                NavigationDestination(
                  icon: Icon(
                    Icons.apps_rounded,
                    color: _indiceTab >= 3 ? tema.primary : tema.textSecondary,
                  ),
                  selectedIcon: Icon(Icons.apps_rounded, color: tema.primary),
                  label: 'Más',
                ),
              ],
            ),
    );
  }

  Widget _construirContenidoTab(AppThemeController tema, bool esEscritorio) {
    switch (_indiceTab) {
      case 0:
        return _construirVistaHome(tema, esEscritorio);
      case 1:
        return MedicosMasterTab(
          key: const ValueKey('tab-medicos-master'),
          usuario: _usuarioActual,
          onActualizado: _cargarDatosGlobalesHome,
        );
      case 2:
        return PacientesMasterTab(
          key: const ValueKey('tab-pacientes-master'),
          usuario: _usuarioActual,
          onActualizado: _cargarDatosGlobalesHome,
        );
      case 3:
        return PlanesMasterTab(
          key: const ValueKey('tab-planes-master'),
          usuario: _usuarioActual,
        );
      case 4:
        return FinanzasMasterTab(
          key: const ValueKey('tab-finanzas-master'),
          usuario: _usuarioActual,
          onActualizado: _cargarDatosGlobalesHome,
        );
      case 5:
        return NotificacionesMasterTab(
          key: const ValueKey('tab-notificaciones-master'),
          usuario: _usuarioActual,
        );
      case 6:
        return AparienciaMasterTab(
          key: const ValueKey('tab-apariencia-master'),
          usuario: _usuarioActual,
        );
      case 7:
        return AjustesMasterTab(
          key: const ValueKey('tab-ajustes-master'),
          usuario: _usuarioActual,
        );
      default:
        final label = _itemsMenu[_indiceTab]['label'] as String;
        final icono = _itemsMenu[_indiceTab]['icono'] as IconData;
        return Container(
          padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
          decoration: BoxDecoration(
            color: tema.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: tema.borderSoft),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 30,
                backgroundColor: tema.primary.withValues(alpha: 0.12),
                child: Icon(icono, color: tema.primary, size: 30),
              ),
              const SizedBox(height: 14),
              Text(
                'Módulo Master: $label',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: tema.textPrimary),
              ),
              const SizedBox(height: 6),
              Text(
                'Esta sección está lista para conectar su vista administrativa correspondiente.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: tema.textSecondary),
              ),
            ],
          ),
        );
    }
  }

  Widget _construirVistaHome(AppThemeController tema, bool esEscritorio) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _construirCabeceraOperativa(tema),
        const SizedBox(height: 14),
        _construirGrid5Kpis(tema, esEscritorio),
        const SizedBox(height: 20),
        if (esEscritorio)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: Column(
                  children: [
                    _construirBloqueSolicitudesMedicos(tema),
                    const SizedBox(height: 18),
                    _construirBloqueActividadReciente(tema),
                  ],
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                flex: 2,
                child: _construirTarjetaAccionesRapidas(tema),
              ),
            ],
          )
        else ...[
          _construirTarjetaAccionesRapidas(tema),
          const SizedBox(height: 16),
          _construirBloqueSolicitudesMedicos(tema),
          const SizedBox(height: 16),
          _construirBloqueActividadReciente(tema),
        ],
      ],
    );
  }

  Widget _construirBannerMaster(
    AppThemeController tema,
    String titulo,
    String avatarUrl,
    bool esEscritorio,
  ) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border(left: BorderSide(color: tema.primary, width: 6)),
        boxShadow: [
          BoxShadow(color: tema.primaryDark.withValues(alpha: 0.06), blurRadius: 12, offset: const Offset(0, 4)),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: tema.primary.withValues(alpha: 0.12),
              border: Border.all(color: tema.primary.withValues(alpha: 0.35), width: 2),
            ),
            child: ClipOval(
              child: avatarUrl.isNotEmpty
                  ? Image.network(
                      avatarUrl,
                      width: 58,
                      height: 58,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Icon(
                        Icons.admin_panel_settings_rounded,
                        color: tema.primary,
                        size: 28,
                      ),
                    )
                  : Icon(Icons.admin_panel_settings_rounded, color: tema.primary, size: 28),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: tema.textPrimary)),
                const SizedBox(height: 4),
                Text(
                  'Administración Global de Plataforma • Rol: Master Admin',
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
          final item = _itemsMenu[index];
          final activo = _indiceTab == index;
          return InkWell(
            onTap: () => _seleccionarTab(index),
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
                    item['label'] as String,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _construirCabeceraOperativa(AppThemeController tema) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Resumen Global y Métricas de la Plataforma',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: tema.textPrimary),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'Actualizar métricas globales',
              onPressed: _cargandoHome ? null : _cargarDatosGlobalesHome,
              icon: _cargandoHome
                  ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: tema.primary))
                  : Icon(Icons.refresh, size: 20, color: tema.primary),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: tema.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: tema.borderSoft),
              ),
              child: Text(
                'Tasa BCV: $_tasaBcvTexto',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: tema.primary),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: tema.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: tema.borderSoft),
              ),
              child: Text(
                'Fecha: $_fechaYHoraTexto',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: tema.textSecondary),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _construirGrid5Kpis(AppThemeController tema, bool esEscritorio) {
    final List kpis = [
      {
        'titulo': 'MÉDICOS ACTIVOS',
        'valor': '$_totalMedicosCount',
        'sub': 'Registrados en red',
        'badge': 'MD',
      },
      {
        'titulo': 'SOLICITUDES',
        'valor': '$_medicosPendientesCount',
        'sub': 'Por aprobar',
        'badge': 'SP',
      },
      {
        'titulo': 'PACIENTES GLOBAL',
        'valor': '$_totalPacientesGlobalCount',
        'sub': 'Total plataforma',
        'badge': 'PG',
      },
      {
        'titulo': 'TOTAL CITAS',
        'valor': '$_citasHoyGlobalCount',
        'sub': 'En toda la red',
        'badge': 'CT',
      },
      {
        'titulo': 'INGRESOS PLANES',
        'valor': '\$${_ingresosPlataformaMes.toStringAsFixed(2)}',
        'sub': 'Consolidado USD',
        'badge': '\$',
      },
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: esEscritorio ? 5 : 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: esEscritorio ? 1.85 : 1.55,
      ),
      itemCount: kpis.length,
      itemBuilder: (_, i) {
        final kpi = kpis[i] as Map;
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: tema.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: tema.borderSoft),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      (kpi['titulo'] ?? '').toString(),
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: tema.textSecondary),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      (kpi['valor'] ?? '').toString(),
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: tema.primary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      (kpi['sub'] ?? '').toString(),
                      style: TextStyle(fontSize: 11, color: tema.textSecondary),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: tema.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  (kpi['badge'] ?? '').toString(),
                  style: TextStyle(fontWeight: FontWeight.bold, color: tema.primary, fontSize: 12),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _construirBloqueSolicitudesMedicos(AppThemeController tema) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Solicitudes de Registro de Médicos',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: tema.textPrimary),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: tema.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${_solicitudesMedicos.length} pendiente(s)',
                  style: TextStyle(fontSize: 11, color: tema.primary, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
            decoration: BoxDecoration(
              color: tema.background,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tema.borderSoft),
            ),
            child: Text(
              'No hay solicitudes de especialistas pendientes por aprobación.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: tema.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirBloqueActividadReciente(AppThemeController tema) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Actividad Reciente del Sistema',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: tema.textPrimary),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: tema.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Auditoría',
                  style: TextStyle(fontSize: 11, color: tema.primary, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
            decoration: BoxDecoration(
              color: tema.background,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tema.borderSoft),
            ),
            child: Text(
              'Sin eventos administrativos recientes registrados.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: tema.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirTarjetaAccionesRapidas(AppThemeController tema) {
    final List acciones = [
      {'icono': Icons.person_add_alt_1_outlined, 'label': 'Gestionar Médicos', 'tab': 1},
      {'icono': Icons.people_outline, 'label': 'Directorio Pacientes', 'tab': 2},
      {'icono': Icons.account_balance_wallet_outlined, 'label': 'Cobranza Pacientes', 'tab': 4},
      {'icono': Icons.card_membership_outlined, 'label': 'Planes y Suscripciones', 'tab': 3},
    ];

    return Container(
      padding: const EdgeInsets.all(20),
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
              Icon(Icons.bolt_rounded, color: tema.primary, size: 20),
              const SizedBox(width: 8),
              Text(
                'Acciones Rápidas Master',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: tema.textPrimary),
              ),
            ],
          ),
          const SizedBox(height: 14),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 3.1,
            children: acciones.map((rawAcc) {
              final acc = rawAcc as Map;
              return ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                onPressed: () => _seleccionarTab(acc['tab'] as int),
                icon: Icon(acc['icono'] as IconData, size: 16),
                label: Text(
                  acc['label'] as String,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
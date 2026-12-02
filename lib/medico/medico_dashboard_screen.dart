import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../core/api_service.dart';
import '../core/theme_service.dart';
import '../auth/login_screen.dart';
import 'tabs/ajustes_medico_tab.dart';
import 'tabs/servicios_medico_tab.dart';
import 'tabs/pacientes_medico_tab.dart';
import 'tabs/citas_medico_tab.dart';
import 'tabs/archivo_medico_tab.dart';
import 'tabs/finanzas_medico_tab.dart' as finanzas_tab;

class MedicoDashboardScreen extends StatefulWidget {
  final Map usuario;

  const MedicoDashboardScreen({super.key, required this.usuario});

  @override
  State<MedicoDashboardScreen> createState() => _MedicoDashboardScreenState();
}

class _MedicoDashboardScreenState extends State<MedicoDashboardScreen> {
  int _indiceTab = 0;
  bool _abrirAgregarPaciente = false;
  bool _abrirAgendarCita = false;
  bool _abrirPresupuesto = false;
  String? _estatusInicialArchivo;
  Map? _pacienteParaArchivo;
  Map? _citaParaArchivo;
  bool _soloVerHistorialPaciente = false;
  String _tasaBcvTexto = 'Cargando...';
  late DateTime _ahora;
  Timer? _relojTimer;
  late Map _usuarioActual;

  // Control de configuración obligatoria para médicos nuevos
  bool _verificandoConfiguracion = true;
  bool _configuracionObligatoriaCompleta = true;
  bool _estabaBloqueadoPreviamente = false;
  List _calendariosMedico = [];

  // Datos operativos dinámicos del Home
  bool _cargandoHome = true;
  double _ingresosHoy = 0.0;
  int _pagosHoyCount = 0;
  double _ingresosSemana = 0.0;
  double _ingresosMes = 0.0;
  int _citasSemanaCount = 0;
  int _totalPacientesCount = 0;
  List _citasAgendadasHoy = [];
  List _citasAtendidasHoy = [];
  Map _pacientesPorId = {};

  final List _itemsMenu = [
    {'icono': Icons.home_outlined, 'label': 'Home'},
    {'icono': Icons.calendar_today_outlined, 'label': 'Mis Citas'},
    {'icono': Icons.monetization_on_outlined, 'label': 'Servicios (\$)'},
    {'icono': Icons.people_outline, 'label': 'Mis Pacientes'},
    {'icono': Icons.folder_open_outlined, 'label': 'Archivo'},
    {'icono': Icons.credit_card_outlined, 'label': 'Finanzas'},
    {'icono': Icons.settings_outlined, 'label': 'Ajustes'},
  ];

  int get _medicoId {
    final uid = int.tryParse((_usuarioActual['user_id'] ?? '0').toString()) ?? 0;
    if (uid > 0) return uid;
    return int.tryParse((_usuarioActual['id'] ?? '0').toString()) ?? 0;
  }

  bool get _profesionalesListo {
    final esp = (_usuarioActual['especialidad'] ?? '').toString().trim();
    final mpps = (_usuarioActual['mpps'] ?? '').toString().trim();
    final cmm = (_usuarioActual['cmm'] ?? '').toString().trim();
    return esp.isNotEmpty && (mpps.isNotEmpty || cmm.isNotEmpty);
  }

  bool get _fiscalesListo {
    final rif = (_usuarioActual['rif_num'] ?? '').toString().replaceAll(RegExp(r'[^0-9]'), '');
    return rif.length >= 6;
  }

  bool get _bancariosListo {
    final metodos = _usuarioActual['metodos_cobro'];
    return metodos is List && metodos.isNotEmpty;
  }

  bool get _sedesListo {
    final sedes = _usuarioActual['sedes'];
    return sedes is List && sedes.isNotEmpty;
  }

  bool get _firmaListo {
    if (_usuarioActual['tiene_firma'] == true ||
        _usuarioActual['tiene_firma'] == 1 ||
        _usuarioActual['firma_configurada'] == true) {
      return true;
    }
    final candidatos = [
      _usuarioActual['firma_url'],
      _usuarioActual['firma'],
      _usuarioActual['firma_digital'],
      _usuarioActual['firma_base64'],
      _usuarioActual['firma_imagen'],
      _usuarioActual['signature_url'],
    ];
    for (final c in candidatos) {
      final val = c?.toString().trim() ?? '';
      if (val.isNotEmpty && val != 'null' && val != 'false' && val != '0') {
        return true;
      }
    }
    return false;
  }

  bool get _calendarioListo {
    return _calendariosMedico.isNotEmpty;
  }

  List<String> get _requisitosFaltantes {
    final faltantes = <String>[];
    if (!_profesionalesListo) faltantes.add('Datos Profesionales (Especialidad y MPPS/CMM)');
    if (!_fiscalesListo) faltantes.add('Datos Fiscales y Correlativos (RIF)');
    if (!_bancariosListo) faltantes.add('Datos Bancarios / Métodos de Cobro');
    if (!_sedesListo) faltantes.add('Sedes de Atención');
    if (!_firmaListo) faltantes.add('Firma Digital del Médico');
    if (!_calendarioListo) faltantes.add('Mi Calendario y Horario de Atención');
    return faltantes;
  }

  bool get _panelBloqueado => !_verificandoConfiguracion && !_configuracionObligatoriaCompleta;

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
    _cargarPerfilMedicoInicial();
    _cargarTasaBcv();
    _cargarDatosOperativosHome();
  }

  @override
  void dispose() {
    _relojTimer?.cancel();
    super.dispose();
  }

  void _evaluarEstadoConfiguracion({bool mostrarModalFelicitacion = false}) {
    final completoAhora = _requisitosFaltantes.isEmpty;

    if (!completoAhora) {
      setState(() {
        _configuracionObligatoriaCompleta = false;
        _estabaBloqueadoPreviamente = true;
        _indiceTab = 6;
      });
    } else {
      final veniaDeBloqueo = _estabaBloqueadoPreviamente;
      setState(() {
        _configuracionObligatoriaCompleta = true;
        _estabaBloqueadoPreviamente = false;
        if (veniaDeBloqueo && _indiceTab == 6) {
          _indiceTab = 0;
        }
      });

      if (veniaDeBloqueo) {
        _cargarDatosOperativosHome();
        if (mostrarModalFelicitacion && mounted) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _mostrarDialogoBienvenidaCompleta();
          });
        }
      }
    }
  }

  void _mostrarDialogoBienvenidaCompleta() {
    final tema = AppThemeController.instance;
    final nombre = _capitalizar((_usuarioActual['nombre'] ?? '').toString());
    final apellido = _capitalizar((_usuarioActual['apellido'] ?? '').toString());
    final sexo = (_usuarioActual['sexo'] ?? '').toString().trim().toLowerCase();
    final prefijo = (sexo == 'femenino' || sexo == 'f') ? 'Dra.' : 'Dr.';
    final tituloMedico = '$prefijo $nombre $apellido'.trim();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: tema.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.green.shade300, width: 2),
                  ),
                  child: Icon(Icons.verified_rounded, color: Colors.green.shade700, size: 38),
                ),
                const SizedBox(height: 16),
                Text(
                  '¡Gracias por completar tus datos, $tituloMedico!',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: tema.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Tu consultorio digital está 100% configurado. Ya puedes utilizar la aplicación con todos sus beneficios: agendar citas, atender pacientes, emitir recetas e informes con tu firma digital, generar presupuestos y gestionar tus finanzas.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.45,
                    color: tema.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          actionsAlignment: MainAxisAlignment.center,
          actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          actions: [
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () => Navigator.pop(ctx),
                icon: const Icon(Icons.rocket_launch_rounded, size: 18),
                label: const Text(
                  'Comenzar a usar GinevApp',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future _cargarPerfilMedicoInicial() async {
    if (_medicoId <= 0) {
      if (mounted) {
        setState(() => _verificandoConfiguracion = false);
      }
      return;
    }

    final res = await ApiService.obtenerAjustesMedico(_medicoId);
    if (!mounted) return;

    if (res is Map && res['status'] == 'success' && res['data'] is Map) {
      final data = res['data'] as Map;
      final perfil = data['perfil'];
      if (perfil is Map) {
        _usuarioActual.addAll(Map.from(perfil));
      }
      if (data['calendarios'] is List) {
        _calendariosMedico = List.from(data['calendarios'] as List);
      }
    }

    if (!_firmaListo) {
      try {
        final uriFirma = Uri.parse('${ApiService.baseUrl}/medico/firma')
            .replace(queryParameters: {'medico_id': _medicoId.toString()});
        final resFirma = await http.get(uriFirma);
        final dataFirma = jsonDecode(resFirma.body);
        if (dataFirma is Map && dataFirma['status'] == 'success') {
          final urlFirma = (dataFirma['firma_url'] ??
                  dataFirma['firma'] ??
                  dataFirma['firma_digital'] ??
                  '')
              .toString()
              .trim();
          if (urlFirma.isNotEmpty && urlFirma != 'null') {
            _usuarioActual['firma_url'] = urlFirma;
          }
        }
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() {
      _verificandoConfiguracion = false;
    });
    _evaluarEstadoConfiguracion(mostrarModalFelicitacion: false);
  }

  void _seleccionarTab(
    int nuevoIndice, {
    bool abrirAgregarPaciente = false,
    bool abrirAgendarCita = false,
    bool abrirPresupuesto = false,
    String? estatusArchivo,
    Map? paciente,
    Map? cita,
    bool soloVerHistorial = false,
  }) {
    if (_panelBloqueado && nuevoIndice != 6) {
      final faltantes = _requisitosFaltantes;
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.amber.shade900,
          content: Text(
            'Completa los ${faltantes.length} requisito(s) pendiente(s) en Ajustes para desbloquear todo el sistema.',
          ),
        ),
      );
      setState(() => _indiceTab = 6);
      return;
    }

    setState(() {
      _indiceTab = nuevoIndice;
      _abrirAgregarPaciente = (nuevoIndice == 3) ? abrirAgregarPaciente : false;
      _abrirAgendarCita = (nuevoIndice == 1) ? abrirAgendarCita : false;
      _abrirPresupuesto = (nuevoIndice == 5) ? abrirPresupuesto : false;
      _estatusInicialArchivo = (nuevoIndice == 4) ? estatusArchivo : null;
      _pacienteParaArchivo = (nuevoIndice == 4) ? paciente : null;
      _citaParaArchivo = (nuevoIndice == 4) ? cita : null;
      _soloVerHistorialPaciente = (nuevoIndice == 4) ? soloVerHistorial : false;
    });
    if (nuevoIndice == 0) {
      _cargarDatosOperativosHome();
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

  String _formatearDuracion(int totalSegundos) {
    final seg = totalSegundos < 0 ? 0 : totalSegundos;
    final horas = (seg ~/ 3600).toString().padLeft(2, '0');
    final minutos = ((seg % 3600) ~/ 60).toString().padLeft(2, '0');
    final segundos = (seg % 60).toString().padLeft(2, '0');
    return '$horas:$minutos:$segundos';
  }

  Future _cargarDatosOperativosHome() async {
    if (_medicoId <= 0) return;
    setState(() => _cargandoHome = true);

    final results = await Future.wait([
      ApiService.obtenerFinanzasMedico(medicoId: _medicoId),
      ApiService.obtenerCitasMedico(medicoId: _medicoId),
      ApiService.obtenerPacientesMedico(medicoId: _medicoId, limit: 'todos'),
    ]);

    if (!mounted) return;

    final hoy = DateTime.now();
    final hoyStr = '${hoy.year}-${hoy.month.toString().padLeft(2, '0')}-${hoy.day.toString().padLeft(2, '0')}';
    final inicioSemana = DateTime(hoy.year, hoy.month, hoy.day).subtract(Duration(days: hoy.weekday - 1));
    final finSemana = inicioSemana.add(const Duration(days: 6, hours: 23, minutes: 59));

    double ingHoy = 0.0;
    int pagosHoy = 0;
    double ingSem = 0.0;
    double ingMes = 0.0;

    final resFin = results[0];
    if (resFin is Map && resFin['status'] == 'success') {
      if (resFin['kpis_medico'] is Map) {
        final kpisSql = resFin['kpis_medico'] as Map;
        ingHoy = double.tryParse((kpisSql['ingresos_hoy_usd'] ?? '0').toString()) ?? 0.0;
        pagosHoy = int.tryParse((kpisSql['pagos_hoy_count'] ?? '0').toString()) ?? 0;
        ingSem = double.tryParse((kpisSql['ingresos_semana_usd'] ?? '0').toString()) ?? 0.0;
        ingMes = double.tryParse((kpisSql['ingresos_mes_usd'] ?? '0').toString()) ?? 0.0;
      } else if (resFin['data'] is List) {
        for (final raw in resFin['data']) {
          if (raw is! Map) continue;
          final concepto = (raw['concepto'] ?? '').toString();
          if (concepto.contains('[EGRESO]')) continue;

          final debe = double.tryParse((raw['debe'] ?? '0').toString()) ?? 0.0;
          final haber = double.tryParse((raw['haber'] ?? '0').toString()) ?? 0.0;
          final monto = debe > 0 ? debe : haber;
          if (monto <= 0) continue;

          final fechaStr = (raw['fecha'] ?? '').toString().trim();
          final fechaMov = DateTime.tryParse(fechaStr.length >= 10 ? fechaStr.substring(0, 10) : fechaStr);
          if (fechaMov == null) continue;

          if (fechaStr.startsWith(hoyStr)) {
            ingHoy += monto;
            pagosHoy++;
          }
          if (!fechaMov.isBefore(inicioSemana) && !fechaMov.isAfter(finSemana)) {
            ingSem += monto;
          }
          if (fechaMov.year == hoy.year && fechaMov.month == hoy.month) {
            ingMes += monto;
          }
        }
      }
    }

    int citasSem = 0;
    final List agendadasHoy = [];
    final List atendidasHoy = [];

    final resCitas = results[1];
    if (resCitas is Map && resCitas['status'] == 'success') {
      final listaCitas = resCitas['data'] ?? resCitas['citas'] ?? [];
      if (listaCitas is List) {
        for (final raw in listaCitas) {
          if (raw is! Map) continue;
          final estado = (raw['estado_cita'] ?? raw['estado'] ?? raw['estatus'] ?? '').toString().toLowerCase().trim();
          final fechaCitaStr = (raw['fecha_cita'] ?? raw['fecha'] ?? '').toString().trim();
          final fechaCita = DateTime.tryParse(fechaCitaStr.length >= 10 ? fechaCitaStr.substring(0, 10) : fechaCitaStr);

          if (fechaCita != null &&
              !fechaCita.isBefore(inicioSemana) &&
              !fechaCita.isAfter(finSemana) &&
              !estado.contains('cancelad')) {
            citasSem++;
          }

          if (fechaCitaStr.startsWith(hoyStr)) {
            if (estado.contains('completad') || estado.contains('atendid')) {
              atendidasHoy.add(Map.from(raw));
            } else if (!estado.contains('cancelad')) {
              agendadasHoy.add(Map.from(raw));
            }
          }
        }
      }
    }

    int totalPac = 0;
    final Map mapaPacientes = {};
    final resPac = results[2];
    if (resPac is Map && resPac['status'] == 'success') {
      if (resPac['data'] is List) {
        final listaPac = resPac['data'] as List;
        totalPac = resPac['total'] != null
            ? (int.tryParse(resPac['total'].toString()) ?? listaPac.length)
            : listaPac.length;
        for (final p in listaPac) {
          if (p is Map) {
            final mapP = Map.from(p);
            final pid = int.tryParse((mapP['user_id'] ?? mapP['id'] ?? '0').toString()) ?? 0;
            if (pid > 0) {
              mapaPacientes[pid] = mapP;
            }
          }
        }
      } else if (resPac['total'] != null) {
        totalPac = int.tryParse(resPac['total'].toString()) ?? 0;
      }
    }

    setState(() {
      _ingresosHoy = ingHoy;
      _pagosHoyCount = pagosHoy;
      _ingresosSemana = ingSem;
      _ingresosMes = ingMes;
      _citasSemanaCount = citasSem;
      _totalPacientesCount = totalPac;
      _citasAgendadasHoy = agendadasHoy;
      _citasAtendidasHoy = atendidasHoy;
      _pacientesPorId = mapaPacientes;
      _cargandoHome = false;
    });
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
                final bloqueado = _panelBloqueado && index != 6;
                return ListTile(
                  leading: Icon(
                    bloqueado ? Icons.lock_outline : (item['icono'] as IconData),
                    color: bloqueado
                        ? tema.textSecondary.withValues(alpha: 0.45)
                        : (activo ? tema.primary : tema.textSecondary),
                  ),
                  title: Text(
                    item['label'] as String,
                    style: TextStyle(
                      fontWeight: activo ? FontWeight.bold : FontWeight.w500,
                      color: bloqueado
                          ? tema.textSecondary.withValues(alpha: 0.5)
                          : (activo ? tema.primary : tema.textPrimary),
                    ),
                  ),
                  trailing: activo
                      ? Icon(Icons.check_circle, color: tema.primary, size: 18)
                      : (bloqueado
                          ? Icon(Icons.lock_rounded, color: tema.textSecondary.withValues(alpha: 0.4), size: 16)
                          : null),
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

  void _mostrarModalDatosPaciente(AppThemeController tema, Map cita) {
    final pid = int.tryParse((cita['paciente_id'] ?? cita['user_id'] ?? '0').toString()) ?? 0;
    final pacExt = (_pacientesPorId[pid] is Map) ? (_pacientesPorId[pid] as Map) : {};

    final nombre = (pacExt['nombre'] ?? cita['paciente_nombre'] ?? cita['nombre'] ?? '').toString().trim();
    final segundoNombre = (pacExt['segundo_nombre'] ?? cita['segundo_nombre'] ?? '').toString().trim();
    final apellido = (pacExt['apellido'] ?? cita['paciente_apellido'] ?? cita['apellido'] ?? '').toString().trim();
    final segundoApellido = (pacExt['segundo_apellido'] ?? cita['segundo_apellido'] ?? '').toString().trim();
    final nombreCompleto = [nombre, segundoNombre, apellido, segundoApellido]
        .where((e) => e.isNotEmpty)
        .join(' ');

    final tipoId = (pacExt['tipo_identificacion'] ?? cita['tipo_identificacion'] ?? 'V').toString().trim();
    final cedula = (pacExt['cedula'] ?? cita['paciente_cedula'] ?? cita['cedula'] ?? 'No registrada').toString().trim();
    final whatsapp = (pacExt['whatsapp'] ?? pacExt['telefono'] ?? cita['paciente_whatsapp'] ?? cita['whatsapp'] ?? 'No registrado').toString().trim();
    final email = (pacExt['email'] ?? cita['paciente_email'] ?? cita['email'] ?? 'No registrado').toString().trim();
    final sexo = (pacExt['sexo'] ?? cita['sexo'] ?? 'No especificado').toString().trim();
    final fechaNac = (pacExt['fecha_nacimiento'] ?? cita['fecha_nacimiento'] ?? '').toString().trim();
    final ocupacion = (pacExt['ocupacion'] ?? cita['ocupacion'] ?? 'No especificada').toString().trim();
    final direccion = (pacExt['direccion_detalle'] ?? pacExt['direccion'] ?? cita['direccion'] ?? 'No registrada').toString().trim();
    final alergias = (pacExt['alergias'] ?? cita['alergias'] ?? 'Ninguna reportada').toString().trim();

    String edadTexto = (pacExt['edad'] ?? cita['edad'] ?? '').toString().trim();
    if (edadTexto.isEmpty && fechaNac.length >= 10) {
      final nacDt = DateTime.tryParse(fechaNac.substring(0, 10));
      if (nacDt != null) {
        int anios = DateTime.now().year - nacDt.year;
        if (DateTime.now().month < nacDt.month ||
            (DateTime.now().month == nacDt.month && DateTime.now().day < nacDt.day)) {
          anios--;
        }
        if (anios >= 0) edadTexto = '$anios años';
      }
    } else if (edadTexto.isNotEmpty && !edadTexto.toLowerCase().contains('año')) {
      edadTexto = '$edadTexto años';
    }

    Widget filaDato(IconData icono, String etiqueta, String valor) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icono, size: 18, color: tema.primary),
            const SizedBox(width: 10),
            SizedBox(
              width: 120,
              child: Text(
                etiqueta,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: tema.textSecondary),
              ),
            ),
            Expanded(
              child: Text(
                valor.isEmpty ? 'No registrado' : valor,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tema.textPrimary),
              ),
            ),
          ],
        ),
      );
    }

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: tema.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          titlePadding: const EdgeInsets.fromLTRB(20, 18, 16, 10),
          title: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: tema.primary.withValues(alpha: 0.12),
                child: Icon(Icons.person_outline, color: tema.primary, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      nombreCompleto.isEmpty ? 'Datos del Paciente' : nombreCompleto,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: tema.textPrimary),
                    ),
                    Text(
                      'Ficha de identificación y contacto',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.normal, color: tema.textSecondary),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(ctx),
                icon: Icon(Icons.close, color: tema.textSecondary, size: 20),
              ),
            ],
          ),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Divider(color: tema.borderSoft, height: 1),
                  const SizedBox(height: 10),
                  filaDato(Icons.badge_outlined, 'Identificación:', cedula == 'No registrada' ? cedula : '$tipoId-$cedula'),
                  filaDato(Icons.phone_android_outlined, 'WhatsApp:', whatsapp),
                  filaDato(Icons.email_outlined, 'Correo:', email),
                  filaDato(Icons.wc_outlined, 'Sexo:', sexo),
                  filaDato(Icons.cake_outlined, 'Edad / Nac.:', [
                    if (edadTexto.isNotEmpty) edadTexto,
                    if (fechaNac.isNotEmpty) fechaNac.split(' ').first,
                  ].join(' • ')),
                  filaDato(Icons.work_outline, 'Ocupación:', ocupacion),
                  filaDato(Icons.location_on_outlined, 'Dirección:', direccion),
                  filaDato(Icons.warning_amber_rounded, 'Alergias:', alergias),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('Cerrar', style: TextStyle(color: tema.textSecondary, fontWeight: FontWeight.w600)),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: tema.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () {
                Navigator.pop(ctx);
                _seleccionarTab(4, cita: cita);
              },
              icon: const Icon(Icons.medical_information_outlined, size: 16),
              label: const Text('Comenzar Consulta', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  Widget _construirBannerConfiguracionObligatoria(AppThemeController tema) {
    final faltantes = _requisitosFaltantes;
    final completados = 6 - faltantes.length;

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.amber.shade50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.amber.shade400, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.lock_person_rounded, color: Colors.amber.shade900, size: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Configuración Inicial Obligatoria ($completados de 6 completados)',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.amber.shade900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Para habilitar tu consultorio digital y navegar por los módulos de consultas, pacientes y finanzas, completa y guarda estas 6 secciones en esta pantalla:',
            style: TextStyle(fontSize: 13, color: Colors.amber.shade900, height: 1.4),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _chipRequisito('Datos Profesionales', _profesionalesListo),
              _chipRequisito('Datos Fiscales y Correlativos', _fiscalesListo),
              _chipRequisito('Datos Bancarios / Cobro', _bancariosListo),
              _chipRequisito('Sedes de Atención', _sedesListo),
              _chipRequisito('Firma Digital del Médico', _firmaListo),
              _chipRequisito('Calendario y Horario', _calendarioListo),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chipRequisito(String titulo, bool listo) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: listo ? Colors.green.shade50 : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: listo ? Colors.green.shade400 : Colors.amber.shade400),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            listo ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
            size: 15,
            color: listo ? Colors.green.shade700 : Colors.amber.shade900,
          ),
          const SizedBox(width: 6),
          Text(
            titulo,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: listo ? Colors.green.shade900 : Colors.amber.shade900,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final esEscritorio = MediaQuery.of(context).size.width >= 900;
    final nombre = _capitalizar((_usuarioActual['nombre'] ?? 'Doctor').toString());
    final apellido = _capitalizar((_usuarioActual['apellido'] ?? '').toString());
    final sexo = (_usuarioActual['sexo'] ?? '').toString().trim().toLowerCase();
    final esFemenino = sexo == 'femenino' || sexo == 'f';
    final prefijo = esFemenino ? 'Dra. ' : 'Dr. ';
    final saludo = esFemenino ? '¡Bienvenida' : '¡Bienvenido';
    final especialidad = (_usuarioActual['especialidad'] ?? 'Ginecología y Obstetricia').toString();
    final avatarUrl = (_usuarioActual['avatar_url'] ?? _usuarioActual['avatarUrl'] ?? '').toString().trim();

    if (_verificandoConfiguracion) {
      return Scaffold(
        backgroundColor: tema.background,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: tema.primary),
              const SizedBox(height: 14),
              Text(
                'Verificando configuración de tu consultorio...',
                style: TextStyle(fontSize: 14, color: tema.textSecondary, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: tema.background,
      appBar: esEscritorio
          ? null
          : AppBar(
              backgroundColor: tema.primaryDark,
              foregroundColor: Colors.white,
              title: const Text('GinevApp Médico', style: TextStyle(fontWeight: FontWeight.bold)),
              actions: [
                if (!_panelBloqueado)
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
                _construirBannerMedico(
                  tema,
                  '$saludo, $prefijo$nombre $apellido!',
                  especialidad,
                  avatarUrl,
                  esEscritorio,
                ),
                const SizedBox(height: 16),
                if (esEscritorio) ...[
                  _construirTopNavbarWeb(tema),
                  const SizedBox(height: 22),
                ],
                if (_panelBloqueado) _construirBannerConfiguracionObligatoria(tema),
                _construirContenidoTab(tema, esEscritorio),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: (esEscritorio || _panelBloqueado)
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
                  icon: Icon(Icons.apps_rounded, color: _indiceTab >= 3 ? tema.primary : tema.textSecondary),
                  selectedIcon: Icon(Icons.apps_rounded, color: tema.primary),
                  label: _indiceTab >= 3 ? (_itemsMenu[_indiceTab]['label'] as String) : 'Más',
                ),
              ],
            ),
    );
  }

  Widget _construirContenidoTab(AppThemeController tema, bool esEscritorio) {
    final tabEfectivo = _panelBloqueado ? 6 : _indiceTab;

    switch (tabEfectivo) {
      case 0:
        return _construirVistaHome(tema, esEscritorio);
      case 1:
        return CitasMedicoTab(
          key: ValueKey('citas-agendar-$_abrirAgendarCita'),
          usuario: _usuarioActual,
          abrirAgendarInicial: _abrirAgendarCita,
          onNavegarModulo: (tabIndex, {paciente, cita}) {
            _seleccionarTab(tabIndex, paciente: paciente, cita: cita);
          },
        );
      case 2:
        return ServiciosMedicoTab(usuario: _usuarioActual);
      case 3:
        return PacientesMedicoTab(
          key: ValueKey('pacientes-agregar-$_abrirAgregarPaciente'),
          usuario: _usuarioActual,
          abrirAgregarInicial: _abrirAgregarPaciente,
          onNavegarModulo: (tabIndex, {paciente, soloVerHistorial = false}) {
            _seleccionarTab(
              tabIndex,
              paciente: paciente,
              soloVerHistorial: soloVerHistorial,
            );
          },
        );
      case 4:
        return ArchivoMedicoTab(
          key: ValueKey(
            'archivo-${_pacienteParaArchivo?['user_id'] ?? 0}-${_citaParaArchivo?['id'] ?? 0}-${_estatusInicialArchivo ?? 'all'}-$_soloVerHistorialPaciente',
          ),
          usuario: _usuarioActual,
          pacienteInicial: _pacienteParaArchivo,
          citaInicial: _citaParaArchivo,
          estatusInicial: _estatusInicialArchivo,
          soloVerHistorialPaciente: _soloVerHistorialPaciente,
          onConsultaGuardada: () {
            _seleccionarTab(0);
          },
        );
      case 5:
        return finanzas_tab.FinanzasMedicoTab(
          key: ValueKey('finanzas-presupuesto-$_abrirPresupuesto'),
          usuario: _usuarioActual,
          abrirPresupuestoInicial: _abrirPresupuesto,
          onTasaActualizada: _cargarTasaBcv,
        );
      case 6:
        return AjustesMedicoTab(
          key: const ValueKey('tab-ajustes-medico'),
          usuario: _usuarioActual,
          onPerfilActualizado: (nuevoPerfil) {
            if (!mounted) return;
            setState(() {
              _usuarioActual.addAll(Map.from(nuevoPerfil));
              widget.usuario.addAll(nuevoPerfil);
              if (nuevoPerfil['calendarios'] is List) {
                _calendariosMedico = List.from(nuevoPerfil['calendarios'] as List);
              }
            });
            _evaluarEstadoConfiguracion(mostrarModalFelicitacion: true);
          },
        );
      default:
        final label = _itemsMenu[tabEfectivo]['label'] as String;
        final icono = _itemsMenu[tabEfectivo]['icono'] as IconData;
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
                'Módulo: $label',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: tema.textPrimary),
              ),
              const SizedBox(height: 6),
              Text(
                'Esta sección está lista para conectar su vista correspondiente.',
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
                    _construirBloqueAgenda(
                      tema,
                      titulo: 'Pacientes Agendados para Hoy',
                      badgeTexto: '${_citasAgendadasHoy.length} pendiente(s)',
                      mensajeVacio: 'No hay citas agendadas para el día de hoy.',
                      citas: _citasAgendadasHoy,
                      esAtendida: false,
                      esEscritorio: esEscritorio,
                    ),
                    const SizedBox(height: 18),
                    _construirBloqueAgenda(
                      tema,
                      titulo: 'Pacientes Atendidos el Día de Hoy',
                      badgeTexto: '${_citasAtendidasHoy.length} completada(s)',
                      mensajeVacio: 'No hay pacientes atendidos registrados el día de hoy.',
                      citas: _citasAtendidasHoy,
                      esAtendida: true,
                      esEscritorio: esEscritorio,
                    ),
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
          _construirBloqueAgenda(
            tema,
            titulo: 'Pacientes Agendados para Hoy',
            badgeTexto: '${_citasAgendadasHoy.length} pendiente(s)',
            mensajeVacio: 'No hay citas agendadas para el día de hoy.',
            citas: _citasAgendadasHoy,
            esAtendida: false,
            esEscritorio: esEscritorio,
          ),
          const SizedBox(height: 16),
          _construirBloqueAgenda(
            tema,
            titulo: 'Pacientes Atendidos el Día de Hoy',
            badgeTexto: '${_citasAtendidasHoy.length} completada(s)',
            mensajeVacio: 'No hay pacientes atendidos registrados el día de hoy.',
            citas: _citasAtendidasHoy,
            esAtendida: true,
            esEscritorio: esEscritorio,
          ),
        ],
      ],
    );
  }

  Widget _construirBannerMedico(
    AppThemeController tema,
    String titulo,
    String especialidad,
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
                        Icons.medical_services_rounded,
                        color: tema.primary,
                        size: 28,
                      ),
                    )
                  : Icon(Icons.medical_services_rounded, color: tema.primary, size: 28),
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
                  'Panel de control médico centralizado • Especialidad: $especialidad',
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
          final bloqueado = _panelBloqueado && index != 6;
          return InkWell(
            onTap: () => _seleccionarTab(index),
            borderRadius: BorderRadius.circular(8),
            child: Opacity(
              opacity: bloqueado ? 0.45 : 1.0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: activo ? tema.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      bloqueado ? Icons.lock_outline : (item['icono'] as IconData),
                      color: Colors.white,
                      size: 17,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      item['label'] as String,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ],
                ),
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
              'Panel Operativo y Estadísticas de Hoy',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: tema.textPrimary),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'Actualizar métricas',
              onPressed: _cargandoHome ? null : _cargarDatosOperativosHome,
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
    final totalCitasHoy = _citasAgendadasHoy.length + _citasAtendidasHoy.length;
    final List kpis = [
      {
        'titulo': 'INGRESOS HOY',
        'valor': '\$${_ingresosHoy.toStringAsFixed(2)}',
        'sub': '$_pagosHoyCount mov. • ${_citasAtendidasHoy.length}/$totalCitasHoy citas',
        'badge': '\$',
      },
      {
        'titulo': 'INGRESOS SEM.',
        'valor': '\$${_ingresosSemana.toStringAsFixed(2)}',
        'sub': 'Semana actual',
        'badge': 'IS',
      },
      {
        'titulo': 'INGRESOS MEN.',
        'valor': '\$${_ingresosMes.toStringAsFixed(2)}',
        'sub': 'Mes en curso',
        'badge': 'IM',
      },
      {
        'titulo': 'CITAS ESTA SEM.',
        'valor': '$_citasSemanaCount',
        'sub': 'Programadas',
        'badge': 'CS',
      },
      {
        'titulo': 'PACIENTES',
        'valor': '$_totalPacientesCount',
        'sub': 'Registrados',
        'badge': 'P',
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
                      maxLines: 1,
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
                      maxLines: 1,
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

  Widget _construirBloqueAgenda(
    AppThemeController tema, {
    required String titulo,
    required String badgeTexto,
    required String mensajeVacio,
    required List citas,
    required bool esAtendida,
    required bool esEscritorio,
  }) {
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
                child: Text(titulo, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: tema.textPrimary)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: tema.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(badgeTexto, style: TextStyle(fontSize: 11, color: tema.primary, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_cargandoHome)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: CircularProgressIndicator(color: tema.primary),
              ),
            )
          else if (citas.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
              decoration: BoxDecoration(
                color: tema.background,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: tema.borderSoft),
              ),
              child: Text(
                mensajeVacio,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: tema.textSecondary),
              ),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: List.generate(citas.length, (idx) {
                final c = citas[idx] as Map;
                final nombrePac =
                    '${c['paciente_nombre'] ?? c['nombre'] ?? 'Paciente'} ${c['paciente_apellido'] ?? c['apellido'] ?? ''}'
                        .trim();
                final motivo = (c['procedimiento'] ?? c['motivo'] ?? c['servicio_nombre'] ?? 'Consulta Médica').toString();
                final estadoRaw = (c['estado_cita'] ?? c['estado'] ?? c['estatus'] ?? 'pendiente').toString().trim();
                final estadoUpper = estadoRaw.toUpperCase();

                final tipoCita = (c['tipo_cita'] ?? c['modalidad'] ?? '').toString().toLowerCase().trim();
                final esOrdenLlegada = tipoCita.contains('llegada') || tipoCita.contains('orden');
                final numLlegada = int.tryParse((c['numero_llegada'] ?? c['turno'] ?? '0').toString()) ?? 0;
                final horaRaw = (c['hora_cita'] ?? c['hora'] ?? '--:--').toString().trim();
                final horaCorta = horaRaw.length >= 5 ? horaRaw.substring(0, 5) : horaRaw;

                final String etiquetaIndicador = esOrdenLlegada ? 'TURNO' : 'HORARIO';
                final String valorIndicador = esOrdenLlegada
                    ? '#${numLlegada > 0 ? numLlegada : (idx + 1)}'
                    : horaCorta;

                final montoVal = double.tryParse(
                      (c['total_usd'] ?? c['monto_usd'] ?? c['monto'] ?? c['precio'] ?? '0').toString(),
                    ) ??
                    0.0;
                final montoTexto = '\$${montoVal.toStringAsFixed(2)}';

                final duracionSeg = int.tryParse((c['duracion_segundos'] ?? '0').toString()) ?? 0;
                final duracionTexto = (c['duracion_formateada'] != null &&
                        c['duracion_formateada'].toString().trim().isNotEmpty)
                    ? c['duracion_formateada'].toString().trim()
                    : _formatearDuracion(duracionSeg);

                Color badgeBg = tema.primary.withValues(alpha: 0.12);
                Color badgeFg = tema.primary;
                if (estadoUpper.contains('ESPERA')) {
                  badgeBg = Colors.amber.shade100;
                  badgeFg = Colors.amber.shade900;
                } else if (estadoUpper.contains('COMPLETAD') || estadoUpper.contains('ATENDID')) {
                  badgeBg = Colors.green.shade100;
                  badgeFg = Colors.green.shade900;
                } else if (estadoUpper.contains('RESERVAD')) {
                  badgeBg = Colors.blue.shade50;
                  badgeFg = Colors.blue.shade800;
                }

                final widgetIndicador = Container(
                  constraints: const BoxConstraints(minWidth: 74),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: tema.primary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: tema.primary.withValues(alpha: 0.25)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        etiquetaIndicador,
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                          color: tema.primary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        valorIndicador,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: tema.textPrimary,
                        ),
                      ),
                    ],
                  ),
                );

                final widgetInfoPaciente = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      nombrePac,
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: tema.textPrimary),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      motivo,
                      style: TextStyle(fontSize: 12, color: tema.textSecondary),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.teal.shade50,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.teal.shade200),
                          ),
                          child: Text(
                            'Consulta: $montoTexto',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Colors.teal.shade900,
                            ),
                          ),
                        ),
                        if (esAtendida)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.indigo.shade50,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: Colors.indigo.shade200),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.timer_outlined, size: 12, color: Colors.indigo.shade900),
                                const SizedBox(width: 4),
                                Text(
                                  duracionTexto,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.indigo.shade900,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            estadoUpper,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: badgeFg,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                );

                final widgetAcciones = Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Tooltip(
                      message: 'Ver datos del paciente',
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: tema.primary,
                          side: BorderSide(color: tema.primary.withValues(alpha: 0.45)),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: () => _mostrarModalDatosPaciente(tema, c),
                        icon: const Icon(Icons.visibility_outlined, size: 16),
                        label: const Text('Ver', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (!esAtendida)
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: tema.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: () => _seleccionarTab(4, cita: c),
                        icon: const Icon(Icons.medical_information_outlined, size: 16),
                        label: const Text('Comenzar Consulta', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.green.shade100,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'ATENDIDA',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.green.shade900),
                        ),
                      ),
                  ],
                );

                return Container(
                  width: double.infinity,
                  margin: EdgeInsets.only(bottom: idx == citas.length - 1 ? 0 : 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: tema.background,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: tema.borderSoft),
                  ),
                  child: esEscritorio
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            widgetIndicador,
                            const SizedBox(width: 14),
                            Expanded(child: widgetInfoPaciente),
                            const SizedBox(width: 12),
                            widgetAcciones,
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                widgetIndicador,
                                const SizedBox(width: 12),
                                Expanded(child: widgetInfoPaciente),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Align(
                              alignment: Alignment.centerRight,
                              child: widgetAcciones,
                            ),
                          ],
                        ),
                );
              }),
            ),
        ],
      ),
    );
  }

  Widget _construirTarjetaAccionesRapidas(AppThemeController tema) {
    final List acciones = [
      {
        'icono': Icons.add_circle_outline,
        'label': 'Nueva Cita',
        'tab': 1,
        'agregarPaciente': false,
        'agendarCita': true,
        'abrirPresupuesto': false,
        'estatusArchivo': null,
      },
      {
        'icono': Icons.person_add_alt_1_outlined,
        'label': 'Nuevo Paciente',
        'tab': 3,
        'agregarPaciente': true,
        'agendarCita': false,
        'abrirPresupuesto': false,
        'estatusArchivo': null,
      },
      {
        'icono': Icons.request_quote_outlined,
        'label': 'Generar Presupuesto',
        'tab': 5,
        'agregarPaciente': false,
        'agendarCita': false,
        'abrirPresupuesto': true,
        'estatusArchivo': null,
      },
      {
        'icono': Icons.pending_actions_outlined,
        'label': 'Pendientes',
        'tab': 4,
        'agregarPaciente': false,
        'agendarCita': false,
        'abrirPresupuesto': false,
        'estatusArchivo': 'Pendiente',
      },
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
                'Actividad y Acciones Rápidas',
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
                onPressed: () => _seleccionarTab(
                  acc['tab'] as int,
                  abrirAgregarPaciente: acc['agregarPaciente'] == true,
                  abrirAgendarCita: acc['agendarCita'] == true,
                  abrirPresupuesto: acc['abrirPresupuesto'] == true,
                  estatusArchivo: acc['estatusArchivo'] as String?,
                ),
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
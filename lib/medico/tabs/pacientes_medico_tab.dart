import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../../core/api_service.dart';
import '../../core/connectivity_service.dart';
import '../../core/offline_database_service.dart';
import '../../core/offline_sync_service.dart';
import '../../core/theme_service.dart';

class PacientesMedicoTab extends StatefulWidget {
  final Map usuario;
  final bool abrirAgregarInicial;
  final void Function(int tabIndex, {Map? paciente, bool soloVerHistorial})? onNavegarModulo;

  const PacientesMedicoTab({
    super.key,
    required this.usuario,
    this.abrirAgregarInicial = false,
    this.onNavegarModulo,
  });

  @override
  State<PacientesMedicoTab> createState() => _PacientesMedicoTabState();
}

class _PacientesMedicoTabState extends State<PacientesMedicoTab> {
  bool _cargando = true;
  bool _modoOffline = false;
  bool _guardando = false;
  bool _mostrarFormularioAgregar = false;
  bool _consultandoCedula = false;
  bool _datosCedulaPrecargados = false;
  String _ultimaCedulaConsultada = '';
  Timer? _debounceCedula;

  List<dynamic> _pacientes = [];
  List<dynamic> _pacientesCacheBase = [];
  int _totalPacientes = 0;
  int _paginaActual = 1;
  String _orden = 'apellido_asc';
  String _limite = '25';

  final _busquedaCtrl = TextEditingController();

  String _tipoId = 'V';
  final _cedulaCtrl = TextEditingController();
  final _nombreCtrl = TextEditingController();
  final _apellidoCtrl = TextEditingController();
  final _whatsappCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _edadCtrl = TextEditingController();
  String _sexo = 'Femenino';

  int _ultimoPendientesSync = 0;

  int get _medicoId {
    final uid = int.tryParse((widget.usuario['user_id'] ?? '0').toString()) ?? 0;
    if (uid > 0) return uid;
    return int.tryParse((widget.usuario['id'] ?? '0').toString()) ?? 0;
  }

  String get _claveCachePacientes => 'pacientes_medico_$_medicoId';

  void _onEstadoSyncCambiado() {
    if (!mounted || kIsWeb) return;
    final sync = OfflineSyncService.instance;
    if (!sync.sincronizando && sync.pendientesCount < _ultimoPendientesSync) {
      _ultimoPendientesSync = sync.pendientesCount;
      unawaited(_cargarPacientes());
    } else {
      _ultimoPendientesSync = sync.pendientesCount;
    }
  }

  @override
  void initState() {
    super.initState();
    _mostrarFormularioAgregar = widget.abrirAgregarInicial;
    if (!kIsWeb) {
      _ultimoPendientesSync = OfflineSyncService.instance.pendientesCount;
      OfflineSyncService.instance.addListener(_onEstadoSyncCambiado);
    }
    _cargarPacientes();
  }

  @override
  void dispose() {
    _debounceCedula?.cancel();
    if (!kIsWeb) {
      OfflineSyncService.instance.removeListener(_onEstadoSyncCambiado);
    }
    _busquedaCtrl.dispose();
    _cedulaCtrl.dispose();
    _nombreCtrl.dispose();
    _apellidoCtrl.dispose();
    _whatsappCtrl.dispose();
    _emailCtrl.dispose();
    _edadCtrl.dispose();
    super.dispose();
  }

  void _onCedulaChanged(String valor) {
    _debounceCedula?.cancel();
    if (_datosCedulaPrecargados) {
      setState(() => _datosCedulaPrecargados = false);
    }
    if (_tipoId != 'V' && _tipoId != 'E') return;
    final digitos = valor.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitos.length < 6) return;

    _debounceCedula = Timer(const Duration(milliseconds: 700), () {
      _consultarCedulaAutomatica();
    });
  }

  Future<void> _consultarCedulaAutomatica({bool forzar = false}) async {
    if (_tipoId != 'V' && _tipoId != 'E') return;
    final digitos = _cedulaCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitos.length < 5) return;

    final claveConsulta = '$_tipoId-$digitos';
    if (!forzar && claveConsulta == _ultimaCedulaConsultada) return;
    if (_consultandoCedula) return;

    final hayRed = kIsWeb ? true : await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed || !mounted) return;

    setState(() {
      _consultandoCedula = true;
      _ultimaCedulaConsultada = claveConsulta;
    });

    dynamic res;
    try {
      res = await ApiService.consultarCedulaVenezuela(
        tipoIdentificacion: _tipoId,
        cedula: digitos,
      );
    } catch (_) {
      res = null;
    }

    if (!mounted) return;
    setState(() => _consultandoCedula = false);

    if (res is! Map) return;

    if (res['ya_existe'] == true) {
      _notificar(
        (res['mensaje'] ?? 'Este número de cédula ya se encuentra registrado en el sistema.').toString(),
        esError: true,
      );
      return;
    }

    if (res['encontrado'] == true) {
      final rawDatos = res['data'] is Map
          ? res['data'] as Map
          : (res['datos'] is Map ? res['datos'] as Map : res);

      final pNombre = (rawDatos['nombre'] ?? rawDatos['primer_nombre'] ?? '').toString().trim();
      final sNombre = (rawDatos['segundo_nombre'] ?? '').toString().trim();
      final pApellido = (rawDatos['apellido'] ?? rawDatos['primer_apellido'] ?? '').toString().trim();
      final sApellido = (rawDatos['segundo_apellido'] ?? '').toString().trim();
      final sexoApi = (rawDatos['sexo'] ?? '').toString().trim();
      final fnacApi = (rawDatos['fecha_nacimiento'] ?? '').toString().trim();
      final emailApi = (rawDatos['email'] ?? '').toString().trim();

      final nombreCompleto = [pNombre, sNombre].where((e) => e.isNotEmpty).join(' ');
      final apellidoCompleto = [pApellido, sApellido].where((e) => e.isNotEmpty).join(' ');

      if (nombreCompleto.isNotEmpty) _nombreCtrl.text = nombreCompleto;
      if (apellidoCompleto.isNotEmpty) _apellidoCtrl.text = apellidoCompleto;
      if (emailApi.isNotEmpty && _emailCtrl.text.trim().isEmpty) {
        _emailCtrl.text = emailApi;
      }

      if (sexoApi.toLowerCase().startsWith('m')) {
        _sexo = 'Masculino';
      } else if (sexoApi.toLowerCase().startsWith('f')) {
        _sexo = 'Femenino';
      }

      if (fnacApi.isNotEmpty && _edadCtrl.text.trim().isEmpty) {
        final dt = DateTime.tryParse(fnacApi);
        if (dt != null) {
          final hoy = DateTime.now();
          int edadCalc = hoy.year - dt.year;
          if (hoy.month < dt.month || (hoy.month == dt.month && hoy.day < dt.day)) {
            edadCalc--;
          }
          if (edadCalc > 0 && edadCalc < 120) {
            _edadCtrl.text = edadCalc.toString();
          }
        }
      }

      setState(() {
        _datosCedulaPrecargados = nombreCompleto.isNotEmpty || apellidoCompleto.isNotEmpty;
      });
    } else if (forzar) {
      _notificar(
        (res['mensaje'] ?? 'No se encontraron datos automáticos para esta cédula.').toString(),
      );
    }
  }

  List<dynamic> _aplicarFiltrosLocales(List<dynamic> fuente) {
    final q = _busquedaCtrl.text.trim().toLowerCase();
    final filtrados = fuente.where((raw) {
      if (raw is! Map) return false;
      if (q.isEmpty) return true;
      final nom = '${raw['nombre'] ?? ''} ${raw['apellido'] ?? ''}'.toLowerCase();
      final ced = (raw['cedula'] ?? '').toString().toLowerCase();
      final wa = (raw['whatsapp'] ?? '').toString().toLowerCase();
      final email = (raw['email'] ?? '').toString().toLowerCase();
      return nom.contains(q) || ced.contains(q) || wa.contains(q) || email.contains(q);
    }).toList();

    filtrados.sort((a, b) {
      final ma = a as Map;
      final mb = b as Map;
      final apA = (ma['apellido'] ?? '').toString().toLowerCase();
      final apB = (mb['apellido'] ?? '').toString().toLowerCase();
      final nomA = (ma['nombre'] ?? '').toString().toLowerCase();
      final nomB = (mb['nombre'] ?? '').toString().toLowerCase();
      switch (_orden) {
        case 'apellido_desc':
          return apB.compareTo(apA);
        case 'nombre_asc':
          return nomA.compareTo(nomB);
        case 'nombre_desc':
          return nomB.compareTo(nomA);
        default:
          return apA.compareTo(apB);
      }
    });

    if (_limite == 'todos') return filtrados;
    final lim = int.tryParse(_limite) ?? 25;
    final inicio = (_paginaActual - 1) * lim;
    if (inicio >= filtrados.length) return filtrados.take(lim).toList();
    return filtrados.skip(inicio).take(lim).toList();
  }

  Future<void> _cargarDesdeCacheLocal() async {
    if (kIsWeb || _medicoId <= 0) return;
    try {
      final snap = await OfflineDatabaseService.instance.obtenerSnapshotPorClave(
        tabla: 'cache_citas',
        columnaClave: 'clave',
        valorClave: _claveCachePacientes,
      );
      if (snap == null || snap['datos_json'] == null || !mounted) return;

      final decoded = jsonDecode(snap['datos_json'].toString());
      if (decoded is! List || decoded.isEmpty) return;

      _pacientesCacheBase = List<dynamic>.from(decoded);
      final visibles = _aplicarFiltrosLocales(_pacientesCacheBase);
      setState(() {
        _pacientes = visibles;
        _totalPacientes = _busquedaCtrl.text.trim().isEmpty
            ? _pacientesCacheBase.length
            : visibles.length;
        _cargando = false;
      });
    } catch (_) {}
  }

  Future<void> _persistirSnapshotPacientesLocal(List<dynamic> listaCompleta) async {
    if (kIsWeb || _medicoId <= 0) return;
    try {
      final limpia = listaCompleta
          .whereType()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      await OfflineDatabaseService.instance.guardarSnapshotGenerico(
        tabla: 'cache_citas',
        registro: {
          'clave': _claveCachePacientes,
          'usuario_id': _medicoId,
          'rol': 'medico_pacientes',
          'datos_json': jsonEncode(limpia),
          'ultima_actualizacion': DateTime.now().toIso8601String(),
        },
      );
    } catch (_) {}
  }

  Future<void> _cargarPacientes() async {
    if (_pacientes.isEmpty) {
      setState(() => _cargando = true);
    }

    await _cargarDesdeCacheLocal();

    final hayRed = kIsWeb ? true : await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed) {
      if (!mounted) return;
      if (_pacientesCacheBase.isNotEmpty) {
        final filtrados = _aplicarFiltrosLocales(_pacientesCacheBase);
        _pacientes = filtrados;
        _totalPacientes = _busquedaCtrl.text.trim().isEmpty
            ? _pacientesCacheBase.length
            : filtrados.length;
      }
      setState(() {
        _modoOffline = !kIsWeb;
        _cargando = false;
      });
      return;
    }

    dynamic res;
    bool falloRed = false;
    try {
      res = await ApiService.obtenerPacientesMedico(
        medicoId: _medicoId,
        search: _busquedaCtrl.text.trim(),
        orden: _orden,
        limit: _limite,
        page: _paginaActual,
      );
    } catch (_) {
      falloRed = true;
    }
    if (!mounted) return;

    if (res is Map && res['status'] == 'success' && res['data'] is List) {
      final listaApi = List<dynamic>.from(res['data']);
      _pacientes = listaApi;
      _totalPacientes = int.tryParse((res['total'] ?? _pacientes.length).toString()) ?? _pacientes.length;

      if (!kIsWeb && _busquedaCtrl.text.trim().isEmpty) {
        if (_limite == 'todos' || listaApi.length >= _totalPacientes) {
          _pacientesCacheBase = List<dynamic>.from(listaApi);
          await _persistirSnapshotPacientesLocal(_pacientesCacheBase);
        } else {
          ApiService.obtenerPacientesMedico(
            medicoId: _medicoId,
            limit: 'todos',
          ).then((resTodos) async {
            if (resTodos is Map && resTodos['status'] == 'success' && resTodos['data'] is List) {
              _pacientesCacheBase = List<dynamic>.from(resTodos['data']);
              await _persistirSnapshotPacientesLocal(_pacientesCacheBase);
            }
          }).catchError((_) {});
        }
      }
      setState(() {
        _modoOffline = false;
        _cargando = false;
      });
    } else {
      falloRed = true;
      if (_pacientesCacheBase.isNotEmpty) {
        final filtrados = _aplicarFiltrosLocales(_pacientesCacheBase);
        _pacientes = filtrados;
        _totalPacientes = _busquedaCtrl.text.trim().isEmpty
            ? _pacientesCacheBase.length
            : filtrados.length;
      }
      setState(() {
        _modoOffline = !kIsWeb && falloRed;
        _cargando = false;
      });
    }
  }

  void _notificar(String msg, {bool esError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: esError ? Colors.red.shade700 : AppThemeController.instance.primary,
      ),
    );
  }

  void _limpiarFormularioPaciente() {
    _debounceCedula?.cancel();
    _tipoId = 'V';
    _cedulaCtrl.clear();
    _nombreCtrl.clear();
    _apellidoCtrl.clear();
    _whatsappCtrl.clear();
    _emailCtrl.clear();
    _edadCtrl.clear();
    _sexo = 'Femenino';
    _datosCedulaPrecargados = false;
    _ultimaCedulaConsultada = '';
  }

  Future<void> _guardarEnColaLocal(String uuidOp, Map<String, dynamic> payload) async {
    await OfflineSyncService.instance.encolarOperacion(
      tipoAccion: 'crear_paciente',
      endpoint: '/pacientes',
      metodo: 'POST',
      payload: payload,
    );
    _ultimoPendientesSync = OfflineSyncService.instance.pendientesCount;

    final tempId = -DateTime.now().millisecondsSinceEpoch;
    final nuevoLocal = {
      'id': tempId,
      'user_id': tempId,
      'uuid_operacion': uuidOp,
      'medico_id': _medicoId,
      'tipo_identificacion': payload['tipo_identificacion'],
      'cedula': payload['cedula'],
      'nombre': payload['nombre'],
      'apellido': payload['apellido'],
      'whatsapp': payload['whatsapp'],
      'email': payload['email'],
      'edad': payload['edad'],
      'sexo': payload['sexo'],
      'pendiente_sync': 1,
    };

    _pacientesCacheBase = [nuevoLocal, ..._pacientesCacheBase];
    await _persistirSnapshotPacientesLocal(_pacientesCacheBase);
    _limpiarFormularioPaciente();
    if (!mounted) return;
    setState(() {
      _pacientes = _aplicarFiltrosLocales(_pacientesCacheBase);
      _totalPacientes = _pacientesCacheBase.length;
      _mostrarFormularioAgregar = false;
      _paginaActual = 1;
      _modoOffline = true;
    });
    _notificar('Sin conexión: paciente guardado offline y encolado para sincronizar');
  }

  Future<void> _guardarNuevoPaciente() async {
    final cedula = _cedulaCtrl.text.trim();
    final nombre = _nombreCtrl.text.trim();
    final apellido = _apellidoCtrl.text.trim();

    if (cedula.isEmpty || nombre.isEmpty || apellido.isEmpty) {
      _notificar('Cédula, nombre y apellido son obligatorios', esError: true);
      return;
    }

    final uuidOp = 'pac_${_medicoId}_${cedula}_${DateTime.now().millisecondsSinceEpoch}';
    final edadInt = int.tryParse(_edadCtrl.text.trim());
    final payload = <String, dynamic>{
      'uuid_operacion': uuidOp,
      'medico_id': _medicoId,
      'tipo_identificacion': _tipoId,
      'cedula': cedula,
      'nombre': nombre,
      'apellido': apellido,
      'whatsapp': _whatsappCtrl.text.trim(),
      'email': _emailCtrl.text.trim(),
      'edad': edadInt,
      'sexo': _sexo,
    };

    setState(() => _guardando = true);

    final hayRed = kIsWeb ? true : await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed && !kIsWeb) {
      setState(() => _guardando = false);
      await _guardarEnColaLocal(uuidOp, payload);
      return;
    }

    dynamic res;
    try {
      res = await ApiService.crearPacienteMedico(payload);
    } catch (_) {
      res = null;
    }
    if (!mounted) return;
    setState(() => _guardando = false);

    if (res is Map && res['status'] == 'success') {
      _notificar((res['mensaje'] ?? 'Paciente registrado correctamente').toString());
      _limpiarFormularioPaciente();
      setState(() {
        _mostrarFormularioAgregar = false;
        _paginaActual = 1;
        _modoOffline = false;
      });
      await _cargarPacientes();
    } else if (!kIsWeb && (res == null || (res is Map && (res['mensaje'] ?? '').toString().contains('Error de conexión')))) {
      await _guardarEnColaLocal(uuidOp, payload);
    } else {
      _notificar(((res is Map ? res['mensaje'] : null) ?? 'No se pudo registrar el paciente').toString(), esError: true);
    }
  }

  String _formatearFechaCorta(dynamic raw) {
    if (raw == null || raw.toString().trim().isEmpty) return '';
    final str = raw.toString().trim();
    final dt = DateTime.tryParse(str.replaceFirst(' ', 'T'));
    if (dt == null) return str;
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final y = dt.year.toString();
    return '$d/$m/$y';
  }

  String _formatearWhatsapp(dynamic raw) {
    final limpio = (raw ?? '').toString().trim();
    if (limpio.isEmpty) return '';
    return limpio.startsWith('+') ? limpio : '+$limpio';
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final anchoPantalla = MediaQuery.of(context).size.width;
    final esEscritorio = anchoPantalla >= 950;
    final esMovil = anchoPantalla < 768;

    return Container(
      padding: EdgeInsets.all(esMovil ? 16 : 22),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.borderSoft),
        boxShadow: [
          BoxShadow(color: tema.primaryDark.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!kIsWeb && _modoOffline) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.amber.shade300),
              ),
              child: Row(
                children: [
                  Icon(Icons.cloud_off_rounded, size: 18, color: Colors.amber.shade900),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Modo sin conexión · Mostrando pacientes guardados en este dispositivo.',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.amber.shade900),
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (esMovil) ...[
            Row(
              children: [
                Icon(Icons.people_alt_outlined, color: tema.primary, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Mis Pacientes',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: tema.textPrimary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: tema.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () {
                setState(() => _mostrarFormularioAgregar = !_mostrarFormularioAgregar);
              },
              icon: Icon(_mostrarFormularioAgregar ? Icons.close : Icons.person_add_alt_1_rounded, size: 19),
              label: Text(
                _mostrarFormularioAgregar ? 'Cerrar Formulario' : 'Agregar Paciente',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ] else
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 12,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.people_alt_outlined, color: tema.primary, size: 24),
                    const SizedBox(width: 10),
                    Text(
                      'Mis Pacientes',
                      style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: tema.textPrimary),
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tema.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () {
                    setState(() => _mostrarFormularioAgregar = !_mostrarFormularioAgregar);
                  },
                  icon: Icon(_mostrarFormularioAgregar ? Icons.close : Icons.person_add_alt_1_rounded, size: 19),
                  label: Text(
                    _mostrarFormularioAgregar ? 'Cerrar Formulario' : 'Agregar Paciente',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 16),

          if (_mostrarFormularioAgregar) ...[
            _construirFormularioAgregarPaciente(tema, esEscritorio),
            const SizedBox(height: 20),
          ],

          if (esMovil) ...[
            TextField(
              controller: _busquedaCtrl,
              onSubmitted: (_) {
                _paginaActual = 1;
                _cargarPacientes();
              },
              decoration: InputDecoration(
                hintText: 'Buscar por nombre o cédula...',
                prefixIcon: const Icon(Icons.search, size: 19),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                isDense: true,
                filled: true,
                fillColor: tema.background,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _orden,
                    isExpanded: true,
                    isDense: true,
                    decoration: InputDecoration(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                      filled: true,
                      fillColor: tema.background,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'apellido_asc', child: Text('Apellido (A - Z)', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 'apellido_desc', child: Text('Apellido (Z - A)', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 'nombre_asc', child: Text('Nombre (A - Z)', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 'nombre_desc', child: Text('Nombre (Z - A)', overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (val) {
                      if (val == null) return;
                      setState(() {
                        _orden = val;
                        _paginaActual = 1;
                      });
                      _cargarPacientes();
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _limite,
                    isExpanded: true,
                    isDense: true,
                    decoration: InputDecoration(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                      filled: true,
                      fillColor: tema.background,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    items: const [
                      DropdownMenuItem(value: '25', child: Text('25 por pág.', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: '50', child: Text('50 por pág.', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: '100', child: Text('100 por pág.', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 'todos', child: Text('Todos', overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (val) {
                      if (val == null) return;
                      setState(() {
                        _limite = val;
                        _paginaActual = 1;
                      });
                      _cargarPacientes();
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: tema.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () {
                _paginaActual = 1;
                _cargarPacientes();
              },
              icon: const Icon(Icons.filter_list_rounded, size: 18),
              label: const Text('Filtrar', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ] else
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: esEscritorio ? 250 : 280,
                  child: TextField(
                    controller: _busquedaCtrl,
                    onSubmitted: (_) {
                      _paginaActual = 1;
                      _cargarPacientes();
                    },
                    decoration: InputDecoration(
                      hintText: 'Buscar por nombre o cédula...',
                      prefixIcon: const Icon(Icons.search, size: 19),
                      isDense: true,
                      filled: true,
                      fillColor: tema.background,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
                SizedBox(
                  width: 195,
                  child: DropdownButtonFormField<String>(
                    initialValue: _orden,
                    isDense: true,
                    decoration: InputDecoration(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      filled: true,
                      fillColor: tema.background,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'apellido_asc', child: Text('Apellido (A - Z)')),
                      DropdownMenuItem(value: 'apellido_desc', child: Text('Apellido (Z - A)')),
                      DropdownMenuItem(value: 'nombre_asc', child: Text('Nombre (A - Z)')),
                      DropdownMenuItem(value: 'nombre_desc', child: Text('Nombre (Z - A)')),
                    ],
                    onChanged: (val) {
                      if (val == null) return;
                      setState(() {
                        _orden = val;
                        _paginaActual = 1;
                      });
                      _cargarPacientes();
                    },
                  ),
                ),
                SizedBox(
                  width: 165,
                  child: DropdownButtonFormField<String>(
                    initialValue: _limite,
                    isDense: true,
                    decoration: InputDecoration(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      filled: true,
                      fillColor: tema.background,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    items: const [
                      DropdownMenuItem(value: '25', child: Text('25 por pág.')),
                      DropdownMenuItem(value: '50', child: Text('50 por pág.')),
                      DropdownMenuItem(value: '100', child: Text('100 por pág.')),
                      DropdownMenuItem(value: 'todos', child: Text('Todos')),
                    ],
                    onChanged: (val) {
                      if (val == null) return;
                      setState(() {
                        _limite = val;
                        _paginaActual = 1;
                      });
                      _cargarPacientes();
                    },
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tema.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () {
                    _paginaActual = 1;
                    _cargarPacientes();
                  },
                  child: const Text('Filtrar', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          const SizedBox(height: 20),

          if (_cargando)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(36),
                child: CircularProgressIndicator(color: tema.primary),
              ),
            )
          else if (_pacientes.isEmpty)
            Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                color: tema.background,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: tema.borderSoft),
              ),
              child: Text(
                'No se encontraron pacientes asociados a tus consultas médicas.',
                textAlign: TextAlign.center,
                style: TextStyle(color: tema.textSecondary, fontStyle: FontStyle.italic),
              ),
            )
          else if (esEscritorio)
            _construirTablaEscritorio(tema)
          else
            _construirTarjetasMovil(tema),

          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Total de pacientes encontrados: $_totalPacientes',
                style: TextStyle(fontSize: 13, color: tema.textSecondary),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _construirFormularioAgregarPaciente(AppThemeController tema, bool esEscritorio) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.primary.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Registrar Nuevo Paciente',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: tema.primaryDark),
                ),
              ),
              if (_datosCedulaPrecargados)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: tema.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: tema.primary.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.verified_user_outlined, size: 15, color: tema.primary),
                      const SizedBox(width: 5),
                      Text(
                        'Datos precargados',
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: tema.primary),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const Divider(height: 22),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              SizedBox(
                width: 95,
                child: DropdownButtonFormField<String>(
                  initialValue: _tipoId,
                  decoration: InputDecoration(
                    labelText: 'Tipo ID',
                    filled: true,
                    fillColor: tema.surface,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'V', child: Text('V')),
                    DropdownMenuItem(value: 'E', child: Text('E')),
                    DropdownMenuItem(value: 'J', child: Text('J')),
                    DropdownMenuItem(value: 'P', child: Text('P')),
                  ],
                  onChanged: (v) {
                    setState(() {
                      _tipoId = v ?? 'V';
                      _ultimaCedulaConsultada = '';
                    });
                    if (_tipoId == 'V' || _tipoId == 'E') {
                      _consultarCedulaAutomatica();
                    }
                  },
                ),
              ),
              SizedBox(
                width: esEscritorio ? 210 : double.infinity,
                child: TextField(
                  controller: _cedulaCtrl,
                  onChanged: _onCedulaChanged,
                  onSubmitted: (_) => _consultarCedulaAutomatica(forzar: true),
                  decoration: InputDecoration(
                    labelText: 'Cédula / Identificación *',
                    filled: true,
                    fillColor: tema.surface,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    suffixIcon: (_tipoId == 'V' || _tipoId == 'E')
                        ? (_consultandoCedula
                            ? Padding(
                                padding: const EdgeInsets.all(12),
                                child: SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: tema.primary,
                                  ),
                                ),
                              )
                            : IconButton(
                                tooltip: 'Consultar cédula',
                                icon: Icon(Icons.search_rounded, color: tema.primary, size: 20),
                                onPressed: () => _consultarCedulaAutomatica(forzar: true),
                              ))
                        : null,
                  ),
                ),
              ),
              SizedBox(
                width: esEscritorio ? 230 : double.infinity,
                child: TextField(
                  controller: _nombreCtrl,
                  decoration: InputDecoration(
                    labelText: 'Nombre *',
                    filled: true,
                    fillColor: tema.surface,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              SizedBox(
                width: esEscritorio ? 230 : double.infinity,
                child: TextField(
                  controller: _apellidoCtrl,
                  decoration: InputDecoration(
                    labelText: 'Apellido *',
                    filled: true,
                    fillColor: tema.surface,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              SizedBox(
                width: esEscritorio ? 190 : double.infinity,
                child: TextField(
                  controller: _whatsappCtrl,
                  decoration: InputDecoration(
                    labelText: 'WhatsApp',
                    hintText: '+584120000000',
                    filled: true,
                    fillColor: tema.surface,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              SizedBox(
                width: esEscritorio ? 240 : double.infinity,
                child: TextField(
                  controller: _emailCtrl,
                  decoration: InputDecoration(
                    labelText: 'Correo Electrónico',
                    filled: true,
                    fillColor: tema.surface,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              SizedBox(
                width: 110,
                child: TextField(
                  controller: _edadCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Edad',
                    filled: true,
                    fillColor: tema.surface,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              SizedBox(
                width: 150,
                child: DropdownButtonFormField<String>(
                  initialValue: _sexo,
                  decoration: InputDecoration(
                    labelText: 'Sexo',
                    filled: true,
                    fillColor: tema.surface,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'Femenino', child: Text('Femenino')),
                    DropdownMenuItem(value: 'Masculino', child: Text('Masculino')),
                  ],
                  onChanged: (v) => setState(() => _sexo = v ?? 'Femenino'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _guardando ? null : _guardarNuevoPaciente,
                icon: _guardando
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Icon(Icons.save_outlined, size: 18),
                label: Text(_guardando ? 'Guardando...' : 'Guardar Paciente', style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () => setState(() => _mostrarFormularioAgregar = false),
                child: const Text('Cancelar'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _construirTablaEscritorio(AppThemeController tema) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tema.borderSoft),
      ),
      clipBehavior: Clip.antiAlias,
      child: Table(
        columnWidths: const {
          0: FlexColumnWidth(1.3),
          1: FlexColumnWidth(1.1),
          2: FlexColumnWidth(1.1),
          3: FlexColumnWidth(1.4),
          4: FlexColumnWidth(2.0),
          5: FlexColumnWidth(0.7),
          6: FlexColumnWidth(1.1),
          7: FlexColumnWidth(1.2),
          8: FlexColumnWidth(1.0),
        },
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            decoration: BoxDecoration(color: tema.background),
            children: const [
              Padding(padding: EdgeInsets.all(12), child: Text('Identificación', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
              Padding(padding: EdgeInsets.all(12), child: Text('Nombre', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
              Padding(padding: EdgeInsets.all(12), child: Text('Apellido', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
              Padding(padding: EdgeInsets.all(12), child: Text('WhatsApp', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
              Padding(padding: EdgeInsets.all(12), child: Text('Email', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
              Padding(padding: EdgeInsets.all(12), child: Text('Edad', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
              Padding(padding: EdgeInsets.all(12), child: Text('Última Cita', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
              Padding(padding: EdgeInsets.all(12), child: Text('Próxima Cita', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
              Padding(padding: EdgeInsets.all(12), child: Text('Acción', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
            ],
          ),
          ..._pacientes.map((pac) {
            final wa = _formatearWhatsapp(pac['whatsapp']);
            final ultima = _formatearFechaCorta(pac['ultima_cita']);
            final proxima = _formatearFechaCorta(pac['proxima_cita']);
            final esPendienteSync = pac['pendiente_sync'] == 1 || pac['pendiente_sync'] == true;

            return TableRow(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: tema.borderSoft))),
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${pac['tipo_identificacion'] ?? 'V'}: ${pac['cedula'] ?? ''}',
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                        ),
                      ),
                      if (esPendienteSync) ...[
                        const SizedBox(width: 4),
                        Tooltip(
                          message: 'Pendiente por sincronizar',
                          child: Icon(Icons.cloud_upload_outlined, size: 15, color: Colors.amber.shade800),
                        ),
                      ],
                    ],
                  ),
                ),
                Padding(padding: const EdgeInsets.all(12), child: Text((pac['nombre'] ?? '').toString(), style: const TextStyle(fontSize: 13))),
                Padding(padding: const EdgeInsets.all(12), child: Text((pac['apellido'] ?? '').toString(), style: const TextStyle(fontSize: 13))),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: wa.isEmpty
                      ? const Text('-', style: TextStyle(color: Colors.grey))
                      : Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(20)),
                          child: Text(wa, style: TextStyle(color: Colors.green.shade800, fontSize: 12, fontWeight: FontWeight.w600)),
                        ),
                ),
                Padding(padding: const EdgeInsets.all(12), child: Text((pac['email'] ?? '').toString(), style: TextStyle(fontSize: 12, color: tema.textSecondary))),
                Padding(padding: const EdgeInsets.all(12), child: Text((pac['edad'] ?? '-').toString(), style: const TextStyle(fontSize: 13))),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    ultima.isEmpty ? 'Sin registros' : ultima,
                    style: TextStyle(fontSize: 12, color: ultima.isEmpty ? Colors.grey : tema.textSecondary, fontStyle: ultima.isEmpty ? FontStyle.italic : FontStyle.normal),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    proxima.isEmpty ? 'Sin cita próxima' : proxima,
                    style: TextStyle(fontSize: 12, color: proxima.isEmpty ? Colors.amber.shade800 : Colors.blue.shade700, fontWeight: FontWeight.w500),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Ver Historia',
                        style: IconButton.styleFrom(
                          backgroundColor: tema.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
                        ),
                        icon: const Icon(Icons.visibility_outlined, size: 17),
                        onPressed: () => widget.onNavegarModulo?.call(
                          4,
                          paciente: Map<String, dynamic>.from(pac),
                          soloVerHistorial: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          }),
        ],
      ),
    );
  }

  Widget _construirTarjetasMovil(AppThemeController tema) {
    return Column(
      children: _pacientes.map((pac) {
        final wa = _formatearWhatsapp(pac['whatsapp']);
        final ultima = _formatearFechaCorta(pac['ultima_cita']);
        final proxima = _formatearFechaCorta(pac['proxima_cita']);
        final esPendienteSync = pac['pendiente_sync'] == 1 || pac['pendiente_sync'] == true;

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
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
                  Expanded(
                    child: Text(
                      '${pac['nombre'] ?? ''} ${pac['apellido'] ?? ''}'.trim(),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${pac['tipo_identificacion'] ?? 'V'}-${pac['cedula'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                      if (esPendienteSync) ...[
                        const SizedBox(width: 4),
                        Icon(Icons.cloud_upload_outlined, size: 16, color: Colors.amber.shade800),
                      ],
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (wa.isNotEmpty) Text('WhatsApp: $wa', style: TextStyle(fontSize: 13, color: Colors.green.shade800, fontWeight: FontWeight.w600)),
              if ((pac['email'] ?? '').toString().isNotEmpty) Text('Email: ${pac['email']}', style: TextStyle(fontSize: 13, color: tema.textSecondary)),
              const SizedBox(height: 6),
              Text(
                'Edad: ${pac['edad'] ?? '-'} • Última: ${ultima.isEmpty ? 'Sin registros' : ultima} • Próxima: ${proxima.isEmpty ? 'Sin cita próxima' : proxima}',
                style: TextStyle(fontSize: 12, color: tema.textSecondary),
              ),
              const Divider(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tema.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () => widget.onNavegarModulo?.call(
                      4,
                      paciente: Map<String, dynamic>.from(pac),
                      soloVerHistorial: true,
                    ),
                    icon: const Icon(Icons.visibility_outlined, size: 17),
                    label: const Text('Ver Historia'),
                  ),
                ],
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/api_service.dart';
import '../../core/connectivity_service.dart';
import '../../core/offline_database_service.dart';
import '../../core/offline_sync_service.dart';
import '../../core/theme_service.dart';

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

const List<String> _kMesesEs = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

const List<String> _kDiasSemanaCortosEs = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];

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
  final _segundoNombreCtrl = TextEditingController();
  final _apellidoCtrl = TextEditingController();
  final _segundoApellidoCtrl = TextEditingController();
  String _paisWaId = 'VE';
  final _whatsappCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  DateTime? _fechaNacimiento;
  String _sexo = 'Femenino';

  int _ultimoPendientesSync = 0;

  int get _medicoId {
    final uid = int.tryParse((widget.usuario['user_id'] ?? '0').toString()) ?? 0;
    if (uid > 0) return uid;
    return int.tryParse((widget.usuario['id'] ?? '0').toString()) ?? 0;
  }

  String get _claveCachePacientes => 'pacientes_medico_$_medicoId';

  String get _prefijoWaActual {
    for (final p in _kPrefijosMundiales) {
      if (p['id'] == _paisWaId) {
        return (p['prefijo'] ?? '58').toString().replaceAll(RegExp(r'\D+'), '');
      }
    }
    return '58';
  }

  /// Normaliza el WhatsApp para almacenamiento en base de datos (sin '+'):
  /// - Venezuela (+58) + "04123216541" -> "584123216541"
  /// - Otro país (+1) + "3473213211" -> "13473213211"
  String get _whatsappNormalizado {
    final prefijo = _prefijoWaActual;
    var digitos = _whatsappCtrl.text.replaceAll(RegExp(r'\D+'), '');
    if (digitos.isEmpty) return '';

    if (_paisWaId == 'VE' || prefijo == '58') {
      if (digitos.startsWith('58') && digitos.length >= 12) {
        final resto = digitos.substring(2).replaceFirst(RegExp(r'^0+'), '');
        return '58$resto';
      }
      digitos = digitos.replaceFirst(RegExp(r'^0+'), '');
      return '58$digitos';
    }

    if (digitos.startsWith(prefijo) && digitos.length > prefijo.length + 7) {
      final resto = digitos.substring(prefijo.length).replaceFirst(RegExp(r'^0+'), '');
      return '$prefijo$resto';
    }

    digitos = digitos.replaceFirst(RegExp(r'^0+'), '');
    return '$prefijo$digitos';
  }

  int? get _edadCalculada {
    final fnac = _fechaNacimiento;
    if (fnac == null) return null;
    final hoy = DateTime.now();
    int edad = hoy.year - fnac.year;
    if (hoy.month < fnac.month || (hoy.month == fnac.month && hoy.day < fnac.day)) {
      edad--;
    }
    return edad < 0 ? 0 : edad;
  }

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
    _segundoNombreCtrl.dispose();
    _apellidoCtrl.dispose();
    _segundoApellidoCtrl.dispose();
    _whatsappCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  DateTime? _parsearFechaApi(String raw) {
    final limpio = raw.trim();
    if (limpio.isEmpty) return null;

    final isoMatch = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(limpio);
    if (isoMatch != null) {
      final y = int.tryParse(isoMatch.group(1)!);
      final m = int.tryParse(isoMatch.group(2)!);
      final d = int.tryParse(isoMatch.group(3)!);
      if (y != null && m != null && d != null && y >= 1910 && y <= DateTime.now().year) {
        return DateTime(y, m, d);
      }
    }

    final latMatch = RegExp(r'^(\d{1,2})[\/\-](\d{1,2})[\/\-](\d{4})').firstMatch(limpio);
    if (latMatch != null) {
      final d = int.tryParse(latMatch.group(1)!);
      final m = int.tryParse(latMatch.group(2)!);
      final y = int.tryParse(latMatch.group(3)!);
      if (y != null && m != null && d != null && y >= 1910 && y <= DateTime.now().year) {
        return DateTime(y, m, d);
      }
    }

    return null;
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

      _nombreCtrl.text = pNombre;
      _segundoNombreCtrl.text = sNombre;
      _apellidoCtrl.text = pApellido;
      _segundoApellidoCtrl.text = sApellido;

      if (emailApi.isNotEmpty && _emailCtrl.text.trim().isEmpty) {
        _emailCtrl.text = emailApi;
      }

      if (sexoApi.toLowerCase().startsWith('m')) {
        _sexo = 'Masculino';
      } else if (sexoApi.toLowerCase().startsWith('f')) {
        _sexo = 'Femenino';
      }

      final fechaParsed = _parsearFechaApi(fnacApi);
      if (fechaParsed != null) {
        _fechaNacimiento = fechaParsed;
      }

      setState(() {
        _datosCedulaPrecargados = pNombre.isNotEmpty || pApellido.isNotEmpty;
      });
    } else if (forzar) {
      _notificar(
        (res['mensaje'] ?? 'No se encontraron datos automáticos para esta cédula.').toString(),
      );
    }
  }

  Future<void> _seleccionarFechaNacimiento() async {
    final tema = AppThemeController.instance;
    final hoy = DateTime.now();
    final seleccionada = await showDialog<DateTime>(
      context: context,
      builder: (_) => _SelectorFechaEspanolDialog(
        tema: tema,
        fechaInicial: _fechaNacimiento ?? DateTime(1995, 1, 1),
        fechaMinima: DateTime(1915, 1, 1),
        fechaMaxima: hoy,
      ),
    );
    if (seleccionada != null && mounted) {
      setState(() => _fechaNacimiento = seleccionada);
    }
  }

  List<dynamic> _aplicarFiltrosLocales(List<dynamic> fuente) {
    final q = _busquedaCtrl.text.trim().toLowerCase();
    final filtrados = fuente.where((raw) {
      if (raw is! Map) return false;
      if (q.isEmpty) return true;
      final nom = '${raw['nombre'] ?? ''} ${raw['segundo_nombre'] ?? ''} ${raw['apellido'] ?? ''} ${raw['segundo_apellido'] ?? ''}'.toLowerCase();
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
    _segundoNombreCtrl.clear();
    _apellidoCtrl.clear();
    _segundoApellidoCtrl.clear();
    _paisWaId = 'VE';
    _whatsappCtrl.clear();
    _emailCtrl.clear();
    _fechaNacimiento = null;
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
      'segundo_nombre': payload['segundo_nombre'],
      'apellido': payload['apellido'],
      'segundo_apellido': payload['segundo_apellido'],
      'whatsapp': payload['whatsapp'],
      'email': payload['email'],
      'fecha_nacimiento': payload['fecha_nacimiento'],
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
    final segundoNombre = _segundoNombreCtrl.text.trim();
    final apellido = _apellidoCtrl.text.trim();
    final segundoApellido = _segundoApellidoCtrl.text.trim();
    final whatsappFinal = _whatsappNormalizado;

    if (cedula.isEmpty || nombre.isEmpty || apellido.isEmpty) {
      _notificar('Cédula, primer nombre y primer apellido son obligatorios', esError: true);
      return;
    }

    if (_whatsappCtrl.text.trim().isNotEmpty && whatsappFinal.length < 8) {
      _notificar('Ingrese un número de WhatsApp válido', esError: true);
      return;
    }

    final fNacStr = _fechaNacimiento == null
        ? ''
        : '${_fechaNacimiento!.year.toString().padLeft(4, '0')}-${_fechaNacimiento!.month.toString().padLeft(2, '0')}-${_fechaNacimiento!.day.toString().padLeft(2, '0')}';

    final uuidOp = 'pac_${_medicoId}_${cedula}_${DateTime.now().millisecondsSinceEpoch}';
    final payload = <String, dynamic>{
      'uuid_operacion': uuidOp,
      'medico_id': _medicoId,
      'tipo_identificacion': _tipoId,
      'cedula': cedula,
      'nombre': nombre,
      'segundo_nombre': segundoNombre,
      'apellido': apellido,
      'segundo_apellido': segundoApellido,
      'whatsapp': whatsappFinal,
      'email': _emailCtrl.text.trim(),
      'fecha_nacimiento': fNacStr.isNotEmpty ? fNacStr : null,
      'edad': _edadCalculada,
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

  InputDecoration _decoracionInputFormulario(
    AppThemeController tema, {
    required String label,
    String? hint,
    Widget? prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: tema.surface,
      labelStyle: TextStyle(color: tema.textSecondary, fontSize: 13.5),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: tema.borderSoft),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: tema.primary, width: 1.6),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
      ),
    );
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
    final textoFecha = _fechaNacimiento == null
        ? 'Seleccionar fecha'
        : '${_fechaNacimiento!.day.toString().padLeft(2, '0')}/${_fechaNacimiento!.month.toString().padLeft(2, '0')}/${_fechaNacimiento!.year}';
    final edadActual = _edadCalculada;
    final waPreview = _whatsappNormalizado;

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
                  decoration: _decoracionInputFormulario(tema, label: 'Tipo ID'),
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
                  decoration: _decoracionInputFormulario(
                    tema,
                    label: 'Cédula / Identificación *',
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
                width: esEscritorio ? 195 : double.infinity,
                child: TextField(
                  controller: _nombreCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: _decoracionInputFormulario(tema, label: 'Nombre *'),
                ),
              ),
              SizedBox(
                width: esEscritorio ? 195 : double.infinity,
                child: TextField(
                  controller: _segundoNombreCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: _decoracionInputFormulario(tema, label: 'Segundo Nombre'),
                ),
              ),
              SizedBox(
                width: esEscritorio ? 195 : double.infinity,
                child: TextField(
                  controller: _apellidoCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: _decoracionInputFormulario(tema, label: 'Apellido *'),
                ),
              ),
              SizedBox(
                width: esEscritorio ? 195 : double.infinity,
                child: TextField(
                  controller: _segundoApellidoCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: _decoracionInputFormulario(tema, label: 'Segundo Apellido'),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.start,
            children: [
              SizedBox(
                width: esEscritorio ? 330 : double.infinity,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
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
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 15),
                              filled: true,
                              fillColor: tema.surface,
                              labelStyle: TextStyle(color: tema.textSecondary, fontSize: 13.5),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(color: tema.borderSoft),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(color: tema.primary, width: 1.6),
                              ),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            items: _kPrefijosMundiales
                                .map(
                                  (c) => DropdownMenuItem<String>(
                                    value: c['id'].toString(),
                                    child: Text(
                                      '${c['bandera']} +${c['prefijo']}',
                                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setState(() => _paisWaId = v);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _whatsappCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            onChanged: (_) => setState(() {}),
                            decoration: _decoracionInputFormulario(
                              tema,
                              label: 'WhatsApp',
                              hint: _paisWaId == 'VE' ? '04123216541' : '3473213211',
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_whatsappCtrl.text.trim().isNotEmpty && waPreview.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4, left: 4),
                        child: Text(
                          'Se almacenará: $waPreview',
                          style: TextStyle(fontSize: 11.5, color: tema.textSecondary, fontWeight: FontWeight.w500),
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(
                width: esEscritorio ? 240 : double.infinity,
                child: TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: _decoracionInputFormulario(tema, label: 'Correo Electrónico'),
                ),
              ),
              SizedBox(
                width: esEscritorio ? 220 : double.infinity,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      onTap: _seleccionarFechaNacimiento,
                      borderRadius: BorderRadius.circular(10),
                      child: InputDecorator(
                        decoration: _decoracionInputFormulario(
                          tema,
                          label: 'Fecha de Nacimiento',
                          suffixIcon: Icon(Icons.calendar_today_rounded, size: 19, color: tema.primary),
                        ),
                        child: Text(
                          textoFecha,
                          style: TextStyle(
                            fontSize: 14,
                            color: _fechaNacimiento == null ? tema.textSecondary : tema.textPrimary,
                          ),
                        ),
                      ),
                    ),
                    if (edadActual != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4, left: 4),
                        child: Text(
                          'Edad calculada: $edadActual años',
                          style: TextStyle(fontSize: 11.5, color: tema.primary, fontWeight: FontWeight.w600),
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(
                width: esEscritorio ? 160 : double.infinity,
                child: DropdownButtonFormField<String>(
                  initialValue: _sexo,
                  decoration: _decoracionInputFormulario(tema, label: 'Sexo'),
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
            final nombresMostrar = [pac['nombre'], pac['segundo_nombre']]
                .where((e) => e != null && e.toString().trim().isNotEmpty)
                .join(' ');
            final apellidosMostrar = [pac['apellido'], pac['segundo_apellido']]
                .where((e) => e != null && e.toString().trim().isNotEmpty)
                .join(' ');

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
                Padding(padding: const EdgeInsets.all(12), child: Text(nombresMostrar, style: const TextStyle(fontSize: 13))),
                Padding(padding: const EdgeInsets.all(12), child: Text(apellidosMostrar, style: const TextStyle(fontSize: 13))),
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
        final nombreCompleto = [
          pac['nombre'],
          pac['segundo_nombre'],
          pac['apellido'],
          pac['segundo_apellido'],
        ].where((e) => e != null && e.toString().trim().isNotEmpty).join(' ');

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
                      nombreCompleto,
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

class _SelectorFechaEspanolDialog extends StatefulWidget {
  final AppThemeController tema;
  final DateTime fechaInicial;
  final DateTime fechaMinima;
  final DateTime fechaMaxima;

  const _SelectorFechaEspanolDialog({
    required this.tema,
    required this.fechaInicial,
    required this.fechaMinima,
    required this.fechaMaxima,
  });

  @override
  State<_SelectorFechaEspanolDialog> createState() => _SelectorFechaEspanolDialogState();
}

class _SelectorFechaEspanolDialogState extends State<_SelectorFechaEspanolDialog> {
  late int _anioVisible;
  late int _mesVisible;
  late DateTime _seleccionada;
  bool _seleccionandoAnio = false;

  @override
  void initState() {
    super.initState();
    _seleccionada = widget.fechaInicial;
    _anioVisible = _seleccionada.year;
    _mesVisible = _seleccionada.month;
  }

  void _mesAnterior() {
    setState(() {
      if (_mesVisible == 1) {
        if (_anioVisible > widget.fechaMinima.year) {
          _anioVisible--;
          _mesVisible = 12;
        }
      } else {
        _mesVisible--;
      }
    });
  }

  void _mesSiguiente() {
    setState(() {
      if (_mesVisible == 12) {
        if (_anioVisible < widget.fechaMaxima.year) {
          _anioVisible++;
          _mesVisible = 1;
        }
      } else {
        _mesVisible++;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tema = widget.tema;
    final primerDia = DateTime(_anioVisible, _mesVisible, 1);
    final diasEnMes = DateTime(_anioVisible, _mesVisible + 1, 0).day;
    final offset = primerDia.weekday - 1;
    final nombreMesCap = '${_kMesesEs[_mesVisible - 1][0].toUpperCase()}${_kMesesEs[_mesVisible - 1].substring(1)}';
    final resumenSel = '${_seleccionada.day.toString().padLeft(2, '0')} de ${_kMesesEs[_seleccionada.month - 1]} de ${_seleccionada.year}';

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
              color: tema.primary,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'SELECCIONAR FECHA DE NACIMIENTO',
                    style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.6),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    resumenSel,
                    style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  InkWell(
                    onTap: () => setState(() => _seleccionandoAnio = !_seleccionandoAnio),
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$nombreMesCap de $_anioVisible',
                            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: tema.textPrimary),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            _seleccionandoAnio ? Icons.arrow_drop_up_rounded : Icons.arrow_drop_down_rounded,
                            color: tema.primary,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (!_seleccionandoAnio)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Mes anterior',
                          icon: const Icon(Icons.chevron_left_rounded),
                          onPressed: _mesAnterior,
                        ),
                        IconButton(
                          tooltip: 'Mes siguiente',
                          icon: const Icon(Icons.chevron_right_rounded),
                          onPressed: _mesSiguiente,
                        ),
                      ],
                    ),
                ],
              ),
            ),
            if (_seleccionandoAnio)
              SizedBox(
                height: 250,
                child: GridView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    childAspectRatio: 2.3,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                  ),
                  itemCount: widget.fechaMaxima.year - widget.fechaMinima.year + 1,
                  itemBuilder: (_, idx) {
                    final anio = widget.fechaMaxima.year - idx;
                    final activo = anio == _anioVisible;
                    return InkWell(
                      onTap: () {
                        setState(() {
                          _anioVisible = anio;
                          _seleccionandoAnio = false;
                        });
                      },
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: activo ? tema.primary : Colors.transparent,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '$anio',
                          style: TextStyle(
                            fontWeight: activo ? FontWeight.bold : FontWeight.w500,
                            color: activo ? Colors.white : tema.textPrimary,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              )
            else ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: _kDiasSemanaCortosEs
                      .map(
                        (d) => Expanded(
                          child: Center(
                            child: Text(
                              d,
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: tema.textSecondary),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    childAspectRatio: 1.05,
                  ),
                  itemCount: offset + diasEnMes,
                  itemBuilder: (_, idx) {
                    if (idx < offset) return const SizedBox.shrink();
                    final dia = idx - offset + 1;
                    final fechaDia = DateTime(_anioVisible, _mesVisible, dia);
                    final deshabilitado = fechaDia.isAfter(widget.fechaMaxima) || fechaDia.isBefore(widget.fechaMinima);
                    final esSel = fechaDia.year == _seleccionada.year &&
                        fechaDia.month == _seleccionada.month &&
                        fechaDia.day == _seleccionada.day;

                    return InkWell(
                      onTap: deshabilitado ? null : () => setState(() => _seleccionada = fechaDia),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        margin: const EdgeInsets.all(2),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: esSel ? tema.primary : Colors.transparent,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '$dia',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: esSel ? FontWeight.bold : FontWeight.normal,
                            color: deshabilitado
                                ? Colors.grey.shade400
                                : (esSel ? Colors.white : tema.textPrimary),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text('Cancelar', style: TextStyle(color: tema.textSecondary, fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tema.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () => Navigator.pop(context, _seleccionada),
                    child: const Text('Aceptar', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
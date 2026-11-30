import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/api_service.dart';
import '../core/role_router.dart';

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

class RegistroMedicoScreen extends StatefulWidget {
  const RegistroMedicoScreen({super.key});

  @override
  State createState() => _RegistroMedicoScreenState();
}

class _RegistroMedicoScreenState extends State {
  int _pasoActual = 0; // 0: Validación SACS | 1: Perfil Médico y OTP | 2: Selección de Plan
  bool _cargando = false;
  bool _cargandoPlanes = true;
  bool _sacsVerificado = false;
  bool _otpEnviado = false;

  String _paisSeleccionado = 'Venezuela';
  String _tipoIdentificacion = 'V';
  String _sexoSeleccionado = 'Femenino';
  String _paisWaId = 'VE';
  String _rifTipo = 'V';
  String? _especialidadSeleccionada;
  String? _universidadSeleccionada;

  List _planesDisponibles = [];
  int? _planSeleccionadoId;

  final _cedulaCtrl = TextEditingController();
  final _nombreCtrl = TextEditingController();
  final _segundoNombreCtrl = TextEditingController();
  final _apellidoCtrl = TextEditingController();
  final _segundoApellidoCtrl = TextEditingController();
  final _fechaNacCtrl = TextEditingController();
  final _ocupacionCtrl = TextEditingController();
  final _mppsCtrl = TextEditingController();
  final _cmmCtrl = TextEditingController();
  final _rifNumeroCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _whatsappCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();

  List _especialidadesCatalogo = [];

  final List _paises = [
    'Venezuela',
    'Colombia',
    'España',
    'Chile',
    'Argentina',
    'Perú',
    'Ecuador',
    'México',
    'Panamá',
    'Estados Unidos',
    'Brasil',
    'Uruguay',
    'Paraguay',
    'Bolivia',
    'Costa Rica',
    'República Dominicana',
    'Guatemala',
    'Honduras',
    'El Salvador',
    'Nicaragua',
    'Puerto Rico',
    'Canadá',
    'Portugal',
    'Italia',
    'Francia',
    'Alemania',
    'Reino Unido',
    'Otro',
  ];

  final List _universidadesVenezuela = [
    'Universidad Central de Venezuela (UCV)',
    'Universidad de Los Andes (ULA)',
    'Universidad del Zulia (LUZ)',
    'Universidad de Carabobo (UC)',
    'Universidad de Oriente (UDO)',
    'Universidad Centroccidental Lisandro Alvarado (UCLA)',
    'Universidad Nacional Experimental Francisco de Miranda (UNEFM)',
    'Universidad Nacional Experimental Rómulo Gallegos (UNERG)',
    'Universidad Nacional Experimental de los Llanos Centrales Rómulo Gallegos',
    'Universidad Nacional Experimental de Guayana (UNEG)',
    'Universidad Nacional Experimental Politécnica de la Fuerza Armada (UNEFA)',
    'Universidad de las Ciencias de la Salud Hugo Chávez Frías (UCS)',
    'Escuela Latinoamericana de Medicina Dr. Salvador Allende (ELAM)',
    'Universidad Católica Andrés Bello (UCAB)',
    'Universidad Metropolitana (UNIMET)',
    'Universidad Monteávila (UMA)',
    'Universidad Santa María (USM)',
    'Universidad José Antonio Páez (UJAP)',
    'Universidad Arturo Michelena (UAM)',
    'Universidad Rafael Urdaneta (URU)',
    'Universidad Dr. Rafael Belloso Chacín (URBE)',
    'Universidad Católica del Táchira (UCAT)',
    'Universidad Nacional Experimental del Táchira (UNET)',
    'Universidad Yacambú (UNY)',
    'Universidad Fermín Toro (UFT)',
    'Universidad Bicentenaria de Aragua (UBA)',
    'Universidad Gran Mariscal de Ayacucho (UGMA)',
    'Universidad de Margarita (UNIMAR)',
    'Universidad Tecnológica del Centro (UNITEC)',
    'Otra Universidad (Extranjera / Reválida)',
  ];

  @override
  void initState() {
    super.initState();
    _cargarEspecialidadesCatalogo();
    _cargarPlanesPublicos();
  }

  Future _cargarPlanesPublicos() async {
    setState(() => _cargandoPlanes = true);
    try {
      final res = await ApiService.obtenerPlanesRegistroMedico();
      if (!mounted) return;
      if (res is Map && res['status'] == 'success' && res['planes'] is List) {
        final lista = [];
        for (final p in (res['planes'] as List)) {
          if (p is Map) {
            lista.add(Map.from(p));
          }
        }
        if (lista.isNotEmpty) {
          int? idInicial;
          for (final p in lista) {
            if (p['destacado'] == true || p['destacado'] == 1) {
              idInicial = int.tryParse((p['id'] ?? '').toString());
              break;
            }
          }
          idInicial ??= int.tryParse((lista.first['id'] ?? '').toString());
          setState(() {
            _planesDisponibles = lista;
            _planSeleccionadoId = idInicial;
            _cargandoPlanes = false;
          });
          return;
        }
      }
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _planesDisponibles = [
        {
          'id': 1,
          'nombre': 'Plan Básico',
          'descripcion': 'Agenda médica, historias clínicas con QR, BioLink y control financiero USD/BCV.',
          'precio_usd': 25.0,
          'duracion_dias': 30,
          'limite_pacientes': 0,
          'limite_citas_mes': 0,
          'limite_asistentes': 1,
          'caracteristicas': [
            'Agenda médica y sala de espera con código QR',
            'Historias clínicas digitales, informes PDF y firma digital',
            'BioLink público personalizado para captación de pacientes',
            'Control financiero dual USD / Bs sincronizado con tasa BCV',
          ],
          'destacado': true,
          'dias_trial': 30,
        }
      ];
      _planSeleccionadoId = 1;
      _cargandoPlanes = false;
    });
  }

  Map? get _planActivoSeleccionado {
    if (_planesDisponibles.isEmpty) return null;
    for (final p in _planesDisponibles) {
      if (p is Map) {
        final pid = int.tryParse((p['id'] ?? '').toString());
        if (pid != null && pid == _planSeleccionadoId) {
          return p;
        }
      }
    }
    return _planesDisponibles.first is Map ? _planesDisponibles.first as Map : null;
  }

  Future _cargarEspecialidadesCatalogo() async {
    try {
      final res = await ApiService.obtenerCatalogos();
      if (!mounted) return;
      if (res is Map) {
        final rawList = res['especialidades'] ??
            (res['data'] is Map ? res['data']['especialidades'] : null);
        if (rawList is List) {
          final nombres = [];
          for (final item in rawList) {
            if (item is Map) {
              final n = (item['nombre'] ?? item['especialidad'] ?? item['titulo'] ?? '').toString().trim();
              if (n.isNotEmpty && !nombres.contains(n)) nombres.add(n);
            } else if (item != null) {
              final n = item.toString().trim();
              if (n.isNotEmpty && !nombres.contains(n)) nombres.add(n);
            }
          }
          if (nombres.isNotEmpty) {
            setState(() => _especialidadesCatalogo = nombres);
          }
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _cedulaCtrl.dispose();
    _nombreCtrl.dispose();
    _segundoNombreCtrl.dispose();
    _apellidoCtrl.dispose();
    _segundoApellidoCtrl.dispose();
    _fechaNacCtrl.dispose();
    _ocupacionCtrl.dispose();
    _mppsCtrl.dispose();
    _cmmCtrl.dispose();
    _rifNumeroCtrl.dispose();
    _emailCtrl.dispose();
    _whatsappCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  void _mostrarMensaje(String texto, {bool esError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(texto),
        backgroundColor: esError ? Colors.red.shade700 : const Color(0xFF0F766E),
      ),
    );
  }

  String _obtenerPrefijoWaActual() {
    for (final item in _kPrefijosMundiales) {
      if (item is Map && item['id'] == _paisWaId) {
        return (item['prefijo'] ?? '58').toString();
      }
    }
    return '58';
  }

  String _normalizarWhatsappPreview(String codigoPais, String rawTel) {
    final cod = codigoPais.replaceAll(RegExp(r'\D+'), '');
    var num = rawTel.replaceAll(RegExp(r'\D+'), '');
    if (num.startsWith(cod) && num.length > cod.length + 5) {
      num = num.substring(cod.length);
    }
    num = num.replaceFirst(RegExp(r'^0+'), '');
    return '$cod$num';
  }

  List _separarPrimeroYSegundo(String texto) {
    final limpio = texto.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (limpio.isEmpty) return ['', ''];
    final tokens = limpio.split(' ');
    if (tokens.length == 1) return [tokens[0], ''];

    const particulas = {'DE', 'DEL', 'LA', 'LAS', 'LOS', 'SAN', 'SANTA', 'MC', 'MAC', 'VAN', 'VON'};
    final primerGrupo = [tokens[0]];
    int idx = 1;

    if (particulas.contains(tokens[0].toUpperCase())) {
      while (idx < tokens.length) {
        primerGrupo.add(tokens[idx]);
        final esPart = particulas.contains(tokens[idx].toUpperCase());
        idx++;
        if (!esPart) break;
      }
    }

    return [primerGrupo.join(' '), tokens.sublist(idx).join(' ')];
  }

  Future _validarIdentidadSacs() async {
    final cedula = _cedulaCtrl.text.trim();
    if (cedula.isEmpty) {
      _mostrarMensaje('Ingresa tu número de documento de identidad.', esError: true);
      return;
    }

    setState(() => _cargando = true);
    final res = await ApiService.validarMedicoSacs(
      pais: _paisSeleccionado,
      tipoIdentificacion: _tipoIdentificacion,
      cedula: cedula,
    );
    if (!mounted) return;
    setState(() => _cargando = false);

    final status = (res['status'] ?? '').toString();
    if (status == 'success') {
      final data = res['data'] is Map ? res['data'] as Map : {};
      var nom1 = (data['nombre'] ?? '').toString().trim();
      var nom2 = (data['segundo_nombre'] ?? '').toString().trim();
      var ape1 = (data['apellido'] ?? '').toString().trim();
      var ape2 = (data['segundo_apellido'] ?? '').toString().trim();

      if (nom2.isEmpty && nom1.contains(' ')) {
        final sep = _separarPrimeroYSegundo(nom1);
        nom1 = sep[0].toString();
        nom2 = sep[1].toString();
      }
      if (ape2.isEmpty && ape1.contains(' ')) {
        final sep = _separarPrimeroYSegundo(ape1);
        ape1 = sep[0].toString();
        ape2 = sep[1].toString();
      }

      setState(() {
        _sacsVerificado = res['sacs_verificado'] == true;
        _nombreCtrl.text = nom1;
        _segundoNombreCtrl.text = nom2;
        _apellidoCtrl.text = ape1;
        _segundoApellidoCtrl.text = ape2;
        _ocupacionCtrl.text = (data['ocupacion'] ?? '').toString();
        _mppsCtrl.text = (data['mpps'] ?? '').toString();
        _pasoActual = 1;
      });
      _mostrarMensaje(
        (res['mensaje'] ?? 'Profesional Verificado y Acreditado').toString(),
      );
    } else {
      _mostrarMensaje(
        (res['mensaje'] ?? 'Tu documento de identidad no pertenece a un médico acreditado en Venezuela.').toString(),
        esError: true,
      );
    }
  }

  Future _enviarCodigoOtp() async {
    if (_whatsappCtrl.text.trim().length < 6) {
      _mostrarMensaje('Ingresa un número de WhatsApp válido.', esError: true);
      return;
    }
    final planNombre = (_planActivoSeleccionado?['nombre'] ?? 'Plan Básico').toString();
    setState(() => _cargando = true);
    final res = await ApiService.enviarOtpRegistroMedico(
      codigoPais: _obtenerPrefijoWaActual(),
      whatsapp: _whatsappCtrl.text.trim(),
      email: _emailCtrl.text.trim(),
      cedula: _cedulaCtrl.text.trim(),
      planNombre: planNombre,
    );
    if (!mounted) return;
    setState(() => _cargando = false);

    if (res['status'] == 'success') {
      setState(() => _otpEnviado = true);
      _mostrarMensaje((res['mensaje'] ?? 'Código enviado a tu WhatsApp.').toString());
    } else {
      _mostrarMensaje((res['mensaje'] ?? 'Error al enviar código OTP.').toString(), esError: true);
    }
  }

  void _avanzarAPasoSuscripcion() {
    if (_nombreCtrl.text.trim().isEmpty ||
        _apellidoCtrl.text.trim().isEmpty ||
        _ocupacionCtrl.text.trim().isEmpty ||
        (_especialidadSeleccionada == null || _especialidadSeleccionada!.isEmpty) ||
        _mppsCtrl.text.trim().isEmpty) {
      _mostrarMensaje(
        'Completa Nombre, Apellido, Profesión/Ocupación, Especialidad y Matrícula MPPS.',
        esError: true,
      );
      return;
    }
    if (!_otpEnviado || _otpCtrl.text.trim().length < 4) {
      _mostrarMensaje('Solicita e ingresa el código de verificación enviado a tu WhatsApp.', esError: true);
      return;
    }
    setState(() => _pasoActual = 2);
  }

  Future _finalizarYActivarTrial() async {
    final planElegido = _planActivoSeleccionado;
    final planId = int.tryParse((planElegido?['id'] ?? _planSeleccionadoId ?? 1).toString()) ?? 1;

    setState(() => _cargando = true);
    final rifNum = _rifNumeroCtrl.text.trim().replaceAll(RegExp(r'\D+'), '');
    final rifCompleto = rifNum.isNotEmpty ? '$_rifTipo-$rifNum' : '';

    final res = await ApiService.completarRegistroMedico({
      'pais': _paisSeleccionado,
      'tipo_identificacion': _tipoIdentificacion,
      'cedula': _cedulaCtrl.text.trim(),
      'nombre': _nombreCtrl.text.trim(),
      'segundo_nombre': _segundoNombreCtrl.text.trim(),
      'apellido': _apellidoCtrl.text.trim(),
      'segundo_apellido': _segundoApellidoCtrl.text.trim(),
      'sexo': _sexoSeleccionado,
      'fecha_nacimiento': _fechaNacCtrl.text.trim(),
      'ocupacion': _ocupacionCtrl.text.trim(),
      'especialidad': _especialidadSeleccionada ?? '',
      'universidad': _universidadSeleccionada ?? '',
      'mpps': _mppsCtrl.text.trim(),
      'cmm': _cmmCtrl.text.trim(),
      'rif_tipo': _rifTipo,
      'rif_numero': rifNum,
      'rif': rifCompleto,
      'email': _emailCtrl.text.trim(),
      'codigo_pais': _obtenerPrefijoWaActual(),
      'whatsapp': _whatsappCtrl.text.trim(),
      'codigo_otp': _otpCtrl.text.trim(),
      'sacs_verificado': _sacsVerificado,
      'plan_id': planId,
    });
    if (!mounted) return;
    setState(() => _cargando = false);

    if (res['status'] == 'success' && res['usuario'] is Map) {
      _mostrarMensaje((res['mensaje'] ?? '¡Cuenta médica activada!').toString());
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => RoleRouter(usuario: res['usuario'] as Map),
        ),
        (route) => false,
      );
    } else {
      _mostrarMensaje((res['mensaje'] ?? 'No se pudo completar el registro.').toString(), esError: true);
    }
  }

  Future _seleccionarFechaNacimiento() async {
    final hoy = DateTime.now();
    final elegida = await showDatePicker(
      context: context,
      initialDate: DateTime(hoy.year - 32, hoy.month, hoy.day),
      firstDate: DateTime(1940),
      lastDate: DateTime(hoy.year - 20, 12, 31),
    );
    if (elegida != null) {
      final y = elegida.year.toString().padLeft(4, '0');
      final m = elegida.month.toString().padLeft(2, '0');
      final d = elegida.day.toString().padLeft(2, '0');
      setState(() => _fechaNacCtrl.text = '$y-$m-$d');
    }
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final esVenezuela = _paisSeleccionado == 'Venezuela';

    return Scaffold(
      backgroundColor: const Color(0xFFF3F6F9),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 700),
              child: Card(
                elevation: 3,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(Icons.medical_services_rounded, color: primary, size: 28),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Registro de Médicos',
                                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                                ),
                                Text(
                                  'GinevApp • Prueba gratuita de 30 días incluida',
                                  style: TextStyle(fontSize: 13, color: Colors.black54),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      _construirIndicadorPasos(primary),
                      const SizedBox(height: 24),
                      if (_pasoActual == 0) _construirPaso1Sacs(primary, esVenezuela),
                      if (_pasoActual == 1) _construirPaso2Datos(primary),
                      if (_pasoActual == 2) _construirPaso3Suscripcion(primary),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _construirIndicadorPasos(Color primary) {
    final titulos = ['1. Validación', '2. Perfil Médico', '3. Elige tu Plan'];
    return Row(
      children: List.generate(titulos.length, (i) {
        final activo = i <= _pasoActual;
        return Expanded(
          child: Container(
            margin: EdgeInsets.only(right: i < 2 ? 8 : 0),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
            decoration: BoxDecoration(
              color: activo ? primary : Colors.grey.shade200,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              titulos[i],
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: activo ? Colors.white : Colors.black54,
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _construirPaso1Sacs(Color primary, bool esVenezuela) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Verificación de Credenciales Profesionales',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        const Text(
          'Validaremos tu documento de identidad automáticamente para proteger tu cuenta y acreditar tu perfil médico.',
          style: TextStyle(fontSize: 13, color: Colors.black54),
        ),
        const SizedBox(height: 18),
        DropdownButtonFormField(
          initialValue: _paisSeleccionado,
          decoration: const InputDecoration(
            labelText: 'País de ejercicio médico',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.public),
          ),
          items: _paises
              .map((p) => DropdownMenuItem(value: p.toString(), child: Text(p.toString())))
              .toList(),
          onChanged: (val) {
            if (val != null) {
              setState(() {
                _paisSeleccionado = val.toString();
                _tipoIdentificacion = _paisSeleccionado == 'Venezuela' ? 'V' : 'P';
                _paisWaId = _paisSeleccionado == 'Venezuela' ? 'VE' : _paisWaId;
              });
            }
          },
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            SizedBox(
              width: 110,
              child: DropdownButtonFormField(
                initialValue: _tipoIdentificacion,
                decoration: const InputDecoration(
                  labelText: 'Tipo',
                  border: OutlineInputBorder(),
                ),
                items: (esVenezuela ? ['V', 'E'] : ['P', 'DNI', 'CC', 'CE'])
                    .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                    .toList(),
                onChanged: (val) {
                  if (val != null) setState(() => _tipoIdentificacion = val.toString());
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _cedulaCtrl,
                keyboardType: esVenezuela ? TextInputType.number : TextInputType.text,
                decoration: InputDecoration(
                  labelText: esVenezuela ? 'Cédula de Identidad' : 'Documento de Identidad',
                  hintText: esVenezuela ? 'Ej. 13720831' : 'Número de documento',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.badge_outlined),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 48,
          child: ElevatedButton.icon(
            onPressed: _cargando ? null : _validarIdentidadSacs,
            style: ElevatedButton.styleFrom(
              backgroundColor: primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            icon: _cargando
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.verified_user_outlined),
            label: Text(
              _cargando
                  ? 'Validando acreditación...'
                  : (esVenezuela ? 'Validar en Registro y Continuar' : 'Continuar'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ],
    );
  }

  Widget _construirPaso2Datos(Color primary) {
    final listaEspecialidades = _especialidadesCatalogo.isNotEmpty
        ? _especialidadesCatalogo
        : [
            'Ginecología y Obstetricia',
            'Medicina General',
            'Medicina Interna',
            'Pediatría',
            'Cardiología',
            'Dermatología',
            'Endocrinología',
            'Gastroenterología',
            'Mastología',
            'Urología',
          ];

    final prefijoActual = _obtenerPrefijoWaActual();
    final waPreview = _whatsappCtrl.text.trim().isNotEmpty
        ? _normalizarWhatsappPreview(prefijoActual, _whatsappCtrl.text.trim())
        : '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_sacsVerificado)
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.green.shade300),
            ),
            child: Row(
              children: [
                Icon(Icons.check_circle, color: Colors.green.shade700),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Profesional Verificado y Acreditado',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: _nombreCtrl,
                decoration: const InputDecoration(
                  labelText: 'Primer Nombre *',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _segundoNombreCtrl,
                decoration: const InputDecoration(
                  labelText: 'Segundo Nombre',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: _apellidoCtrl,
                decoration: const InputDecoration(
                  labelText: 'Primer Apellido *',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _segundoApellidoCtrl,
                decoration: const InputDecoration(
                  labelText: 'Segundo Apellido',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField(
                initialValue: _sexoSeleccionado,
                decoration: const InputDecoration(
                  labelText: 'Género (Dr./Dra.) *',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'Femenino', child: Text('Femenino (Dra.)')),
                  DropdownMenuItem(value: 'Masculino', child: Text('Masculino (Dr.)')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _sexoSeleccionado = v.toString());
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _fechaNacCtrl,
                readOnly: true,
                onTap: _seleccionarFechaNacimiento,
                decoration: const InputDecoration(
                  labelText: 'Fecha Nacimiento',
                  border: OutlineInputBorder(),
                  suffixIcon: Icon(Icons.calendar_today, size: 18),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _ocupacionCtrl,
          decoration: const InputDecoration(
            labelText: 'Profesión/Ocupación *',
            hintText: 'Ej. Médico(a) Cirujano(a)',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField(
          initialValue: _especialidadSeleccionada,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Especialidad *',
            border: OutlineInputBorder(),
          ),
          items: listaEspecialidades
              .map((e) => DropdownMenuItem(value: e.toString(), child: Text(e.toString())))
              .toList(),
          onChanged: (val) {
            setState(() => _especialidadSeleccionada = val?.toString());
          },
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField(
          initialValue: _universidadSeleccionada,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Universidad de Egreso',
            border: OutlineInputBorder(),
          ),
          items: _universidadesVenezuela
              .map(
                (u) => DropdownMenuItem(
                  value: u.toString(),
                  child: Text(u.toString(), overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: (val) {
            setState(() => _universidadSeleccionada = val?.toString());
          },
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: _mppsCtrl,
                readOnly: _sacsVerificado && _mppsCtrl.text.trim().isNotEmpty,
                decoration: const InputDecoration(
                  labelText: 'Matrícula MPPS *',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _cmmCtrl,
                decoration: const InputDecoration(
                  labelText: 'Colegio de Médicos',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            SizedBox(
              width: 78,
              child: DropdownButtonFormField(
                initialValue: _rifTipo,
                decoration: const InputDecoration(
                  labelText: 'RIF',
                  border: OutlineInputBorder(),
                ),
                items: ['V', 'E', 'J', 'G']
                    .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                    .toList(),
                onChanged: (val) {
                  if (val != null) setState(() => _rifTipo = val.toString());
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextFormField(
                controller: _rifNumeroCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Número RIF (Opcional)',
                  hintText: '137208310',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Correo Electrónico',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.email_outlined),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        const Text(
          'Verificación de WhatsApp (Acceso al Sistema) *',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            SizedBox(
              width: 125,
              child: DropdownButtonFormField(
                initialValue: _paisWaId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Prefijo',
                  border: OutlineInputBorder(),
                ),
                items: _kPrefijosMundiales
                    .map(
                      (c) => DropdownMenuItem(
                        value: c['id'].toString(),
                        child: Text('${c['bandera']} +${c['prefijo']}'),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _paisWaId = v.toString());
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextFormField(
                controller: _whatsappCtrl,
                keyboardType: TextInputType.phone,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Número WhatsApp *',
                  hintText: '4126543211',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 54,
              child: ElevatedButton(
                onPressed: _cargando ? null : _enviarCodigoOtp,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF15803D),
                  foregroundColor: Colors.white,
                ),
                child: Text(_otpEnviado ? 'Reenviar' : 'Enviar OTP'),
              ),
            ),
          ],
        ),
        if (waPreview.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Formato normalizado de registro: $waPreview',
              style: const TextStyle(fontSize: 11, color: Colors.black54),
            ),
          ),
        if (_otpEnviado) ...[
          const SizedBox(height: 12),
          TextFormField(
            controller: _otpCtrl,
            keyboardType: TextInputType.number,
            maxLength: 6,
            decoration: const InputDecoration(
              labelText: 'Código OTP recibido en WhatsApp *',
              hintText: '6 dígitos',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.lock_clock_outlined),
            ),
          ),
        ],
        const SizedBox(height: 18),
        Row(
          children: [
            TextButton.icon(
              onPressed: () => setState(() => _pasoActual = 0),
              icon: const Icon(Icons.arrow_back),
              label: const Text('Atrás'),
            ),
            const Spacer(),
            ElevatedButton.icon(
              onPressed: _avanzarAPasoSuscripcion,
              style: ElevatedButton.styleFrom(
                backgroundColor: primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              ),
              icon: const Icon(Icons.arrow_forward),
              label: const Text('Continuar a Suscripción'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _construirPaso3Suscripcion(Color primary) {
    final venceTrial = DateTime.now().add(const Duration(days: 30));
    final fechaVencStr =
        '${venceTrial.day.toString().padLeft(2, '0')}/${venceTrial.month.toString().padLeft(2, '0')}/${venceTrial.year}';

    if (_cargandoPlanes) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Selecciona tu Plan Comercial',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          'Todos los planes incluyen 30 días de prueba gratuita sin compromiso (hasta el $fechaVencStr).',
          style: const TextStyle(fontSize: 13, color: Colors.black54),
        ),
        const SizedBox(height: 16),
        ..._planesDisponibles.map((itemPlan) {
          final plan = itemPlan is Map ? itemPlan : {};
          final pid = int.tryParse((plan['id'] ?? '0').toString()) ?? 0;
          final seleccionado = pid == _planSeleccionadoId;
          final destacado = plan['destacado'] == true || plan['destacado'] == 1;
          final nombre = (plan['nombre'] ?? 'Plan').toString();
          final descripcion = (plan['descripcion'] ?? '').toString().trim();
          final precio = double.tryParse((plan['precio_usd'] ?? '0').toString()) ?? 0.0;
          final duracion = int.tryParse((plan['duracion_dias'] ?? '30').toString()) ?? 30;
          final limPac = int.tryParse((plan['limite_pacientes'] ?? '0').toString()) ?? 0;
          final limCitas = int.tryParse((plan['limite_citas_mes'] ?? '0').toString()) ?? 0;
          final limAsis = int.tryParse((plan['limite_asistentes'] ?? '1').toString()) ?? 1;
          final caract = <String>[];
          if (plan['caracteristicas'] is List) {
            for (final item in (plan['caracteristicas'] as List)) {
              for (final parte in item.toString().split(',')) {
                final limpio = parte.replaceAll(RegExp(r'^[\[\]\s]+|[\[\]\s]+$'), '').trim();
                if (limpio.isNotEmpty) caract.add(limpio);
              }
            }
          } else if (plan['caracteristicas'] != null) {
            for (final parte in plan['caracteristicas'].toString().split(',')) {
              final limpio = parte.replaceAll(RegExp(r'^[\[\]\s]+|[\[\]\s]+$'), '').trim();
              if (limpio.isNotEmpty) caract.add(limpio);
            }
          }

          return GestureDetector(
            onTap: () => setState(() => _planSeleccionadoId = pid),
            child: Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: seleccionado ? primary.withValues(alpha: 0.06) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: seleccionado ? primary : Colors.grey.shade300,
                  width: seleccionado ? 2 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        seleccionado ? Icons.radio_button_checked : Icons.radio_button_off,
                        color: seleccionado ? primary : Colors.grey,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          nombre,
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                        ),
                      ),
                      if (destacado)
                        Container(
                          margin: const EdgeInsets.only(right: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade800,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Text(
                            'RECOMENDADO',
                            style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                          ),
                        ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.green.shade700,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          '30 DÍAS GRATIS',
                          style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const Text(
                        '\$0.00',
                        style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Color(0xFF0F766E)),
                      ),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Text(
                          'hoy • Luego \$${precio.toStringAsFixed(2)} USD / $duracion días',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.black87),
                        ),
                      ),
                    ],
                  ),
                  if (descripcion.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      descripcion,
                      style: const TextStyle(fontSize: 13, color: Colors.black87),
                    ),
                  ],
                  const Divider(height: 20),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _chipLimite(
                        Icons.people_outline,
                        limPac > 0 ? 'Hasta $limPac pacientes' : 'Pacientes ilimitados',
                      ),
                      _chipLimite(
                        Icons.event_available_outlined,
                        limCitas > 0 ? '$limCitas citas/mes' : 'Citas ilimitadas',
                      ),
                      _chipLimite(
                        Icons.support_agent_outlined,
                        limAsis == 1 ? '1 asistente' : '$limAsis asistentes',
                      ),
                    ],
                  ),
                  if (caract.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    ...caract.map(
                      (c) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.check, size: 16, color: primary),
                            const SizedBox(width: 6),
                            Expanded(child: Text(c.toString(), style: const TextStyle(fontSize: 13))),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        }),
        const SizedBox(height: 12),
        Row(
          children: [
            TextButton.icon(
              onPressed: _cargando ? null : () => setState(() => _pasoActual = 1),
              icon: const Icon(Icons.arrow_back),
              label: const Text('Atrás'),
            ),
            const Spacer(),
            ElevatedButton.icon(
              onPressed: _cargando ? null : _finalizarYActivarTrial,
              style: ElevatedButton.styleFrom(
                backgroundColor: primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: _cargando
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.rocket_launch_outlined),
              label: Text(
                _cargando ? 'Creando consultorio...' : 'Activar 30 Días Gratis',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _chipLimite(IconData icon, String texto) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.black54),
          const SizedBox(width: 5),
          Text(texto, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
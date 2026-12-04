import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'core/api_service.dart';
import 'core/theme_service.dart';
import 'core/splash_screen.dart';
import 'core/role_router.dart';
import 'core/connectivity_service.dart';
import 'core/offline_database_service.dart';
import 'core/offline_sync_service.dart';
import 'auth/login_screen.dart';
import 'publico/medico_biolink_screen.dart';
import 'publico/registro_medico_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();

  if (!kIsWeb) {
    await OfflineDatabaseService.instance.inicializar();
    await ConnectivityService.instance.inicializar();
    await OfflineSyncService.instance.inicializar();
  }

  try {
    await AppThemeController.instance.cargarTemaDesdeApi();
  } catch (_) {}

  final sesion = await ApiService.obtenerUsuarioGuardado();
  runApp(GinevApp(usuarioInicial: sesion));
}

class GinevApp extends StatelessWidget {
  final Map? usuarioInicial;

  const GinevApp({super.key, this.usuarioInicial});

  bool _esRutaRegistroMedico(Uri uri) {
    final regParam = (uri.queryParameters['registro'] ?? '').trim().toLowerCase();
    if (regParam == 'medico' || regParam == 'especialista') {
      return true;
    }

    if (uri.fragment.isNotEmpty) {
      final fragUri = Uri.tryParse(
        uri.fragment.startsWith('/') ? uri.fragment : '/${uri.fragment}',
      );
      if (fragUri != null) {
        final fragReg = (fragUri.queryParameters['registro'] ?? '').trim().toLowerCase();
        if (fragReg == 'medico' || fragReg == 'especialista') {
          return true;
        }
        final segs = fragUri.pathSegments;
        if (segs.isNotEmpty &&
            (segs[0] == 'registro-medico' || segs[0] == 'unete-como-especialista')) {
          return true;
        }
      }
    }

    final pathSegs = uri.pathSegments;
    if (pathSegs.isNotEmpty &&
        (pathSegs[0] == 'registro-medico' || pathSegs[0] == 'unete-como-especialista')) {
      return true;
    }

    return false;
  }

  String? _detectarSlugBiolinkInicial(Uri uri) {
    final querySlug = uri.queryParameters['dr'] ??
        uri.queryParameters['medico'] ??
        uri.queryParameters['biolink'] ??
        uri.queryParameters['slug'];
    if (querySlug != null && querySlug.trim().isNotEmpty) {
      return querySlug.trim();
    }

    if (uri.fragment.isNotEmpty) {
      final fragUri = Uri.tryParse(
        uri.fragment.startsWith('/') ? uri.fragment : '/${uri.fragment}',
      );
      if (fragUri != null) {
        final fragQuery = fragUri.queryParameters['dr'] ??
            fragUri.queryParameters['medico'] ??
            fragUri.queryParameters['biolink'] ??
            fragUri.queryParameters['slug'];
        if (fragQuery != null && fragQuery.trim().isNotEmpty) {
          return fragQuery.trim();
        }
        final segs = fragUri.pathSegments;
        if (segs.length >= 2 &&
            (segs[0] == 'dr' || segs[0] == 'medico' || segs[0] == 'biolink')) {
          return segs[1].trim();
        }
      }
    }

    final pathSegs = uri.pathSegments;
    if (pathSegs.length >= 2 &&
        (pathSegs[0] == 'dr' || pathSegs[0] == 'medico' || pathSegs[0] == 'biolink')) {
      return pathSegs[1].trim();
    }

    return null;
  }

  @override
  Widget build(BuildContext context) {
    final uriActual = Uri.base;
    final esRegistroMedico = _esRutaRegistroMedico(uriActual);
    final slugPublico = _detectarSlugBiolinkInicial(uriActual);

    final Widget pantallaBase = usuarioInicial != null
        ? RoleRouter(usuario: usuarioInicial!)
        : const LoginScreen();

    final Widget pantallaInicial = esRegistroMedico
        ? const RegistroMedicoScreen()
        : (slugPublico != null
            ? MedicoBiolinkScreen(slugOId: slugPublico)
            : (kIsWeb
                ? pantallaBase
                : GinevSplashScreen(usuarioInicial: usuarioInicial)));

    return AnimatedBuilder(
      animation: AppThemeController.instance,
      child: pantallaInicial,
      builder: (context, child) {
        return MaterialApp(
          title: 'GinevApp - Gestión Médica',
          debugShowCheckedModeBanner: false,
          theme: AppThemeController.instance.construirThemeData(),
          home: child,
          onGenerateRoute: (settings) {
            final nombreRuta = settings.name ?? '';
            final rutaUri = Uri.tryParse(nombreRuta);
            if (rutaUri != null) {
              if (_esRutaRegistroMedico(rutaUri)) {
                return MaterialPageRoute(
                  builder: (_) => const RegistroMedicoScreen(),
                );
              }
              final segs = rutaUri.pathSegments;
              if (segs.length >= 2 &&
                  (segs[0] == 'dr' || segs[0] == 'medico' || segs[0] == 'biolink')) {
                return MaterialPageRoute(
                  builder: (_) => MedicoBiolinkScreen(slugOId: segs[1]),
                );
              }
            }
            return null;
          },
        );
      },
    );
  }
}
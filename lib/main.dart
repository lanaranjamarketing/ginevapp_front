import 'package:flutter/material.dart';
import 'core/api_service.dart';
import 'core/theme_service.dart';
import 'core/role_router.dart';
import 'auth/login_screen.dart';
import 'publico/medico_biolink_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppThemeController.instance.cargarTemaDesdeApi();
  final sesion = await ApiService.obtenerUsuarioGuardado();
  runApp(GinevApp(usuarioInicial: sesion));
}

class GinevApp extends StatelessWidget {
  final Map? usuarioInicial;

  const GinevApp({super.key, this.usuarioInicial});

  String? _detectarSlugBiolinkInicial() {
    final uri = Uri.base;

    // 1. Query parameters directos: ?dr=slug, ?medico=slug, ?biolink=slug o ?slug=slug
    final querySlug = uri.queryParameters['dr'] ??
        uri.queryParameters['medico'] ??
        uri.queryParameters['biolink'] ??
        uri.queryParameters['slug'];
    if (querySlug != null && querySlug.trim().isNotEmpty) {
      return querySlug.trim();
    }

    // 2. Fragmento hash en Flutter Web: #/dr/slug, #/medico/slug o #/biolink/slug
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

    // 3. Ruta directa sin hash: /dr/slug, /medico/slug o /biolink/slug
    final pathSegs = uri.pathSegments;
    if (pathSegs.length >= 2 &&
        (pathSegs[0] == 'dr' || pathSegs[0] == 'medico' || pathSegs[0] == 'biolink')) {
      return pathSegs[1].trim();
    }

    return null;
  }

  @override
  Widget build(BuildContext context) {
    final slugPublico = _detectarSlugBiolinkInicial();

    final Widget pantallaInicial = slugPublico != null
        ? MedicoBiolinkScreen(slugOId: slugPublico)
        : (usuarioInicial != null
            ? RoleRouter(usuario: usuarioInicial!)
            : const LoginScreen());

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
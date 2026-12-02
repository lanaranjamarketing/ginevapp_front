import 'package:flutter/material.dart';
import 'api_service.dart';
import 'role_router.dart';
import '../auth/login_screen.dart';

class GinevSplashScreen extends StatefulWidget {
  final Map? usuarioInicial;

  const GinevSplashScreen({super.key, this.usuarioInicial});

  @override
  State<GinevSplashScreen> createState() => _GinevSplashScreenState();
}

class _GinevSplashScreenState extends State<GinevSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  late final Animation<double> _iconoFade;
  late final Animation<double> _iconoScale;
  late final Animation<Offset> _iconoOffset;
  late final Animation<double> _logoFade;
  late final Animation<Offset> _logoOffset;

  bool _navego = false;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1850),
    );

    // 1. Entrada del ícono G
    _iconoFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.35, curve: Curves.easeOut),
    );

    _iconoScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.78, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 60,
      ),
      // 2. Pulso sutil
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 1.08)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 20,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.08, end: 1.0)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 20,
      ),
    ]).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.60),
      ),
    );

    // 3. Mover el ícono a la izquierda para dar paso al logo/nombre
    _iconoOffset = Tween<Offset>(
      begin: const Offset(0.55, 0.0),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.55, 0.85, curve: Curves.easeInOutCubic),
      ),
    );

    // 4. Revelar el logotipo / nombre GINEV APP
    _logoFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.62, 0.90, curve: Curves.easeOut),
    );

    _logoOffset = Tween<Offset>(
      begin: const Offset(-0.12, 0.0),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.62, 0.90, curve: Curves.easeOutCubic),
      ),
    );

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _irSiguientePantalla();
      }
    });

    _controller.forward();
  }

  Future<void> _irSiguientePantalla() async {
    if (_navego || !mounted) return;
    _navego = true;

    final sesion = widget.usuarioInicial ?? await ApiService.obtenerUsuarioGuardado();
    if (!mounted) return;

    final Widget destino = sesion != null
        ? RoleRouter(usuario: sesion)
        : const LoginScreen();

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => destino,
        transitionsBuilder: (_, animation, __, child) {
          return FadeTransition(opacity: animation, child: child);
        },
        transitionDuration: const Duration(milliseconds: 300),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              FadeTransition(
                opacity: _iconoFade,
                child: SlideTransition(
                  position: _iconoOffset,
                  child: ScaleTransition(
                    scale: _iconoScale,
                    child: Image.asset(
                      'assets/icon/app_icon.png',
                      width: 76,
                      height: 76,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              FadeTransition(
                opacity: _logoFade,
                child: SlideTransition(
                  position: _logoOffset,
                  child: const Text(
                    'GINEV APP',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.4,
                      color: Color(0xFF4A0E2E),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
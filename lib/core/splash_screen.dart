import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'api_service.dart';
import 'connectivity_service.dart';
import 'offline_sync_service.dart';
import 'role_router.dart';
import '../auth/login_screen.dart';

class GinevSplashScreen extends StatefulWidget {
  final Map? usuarioInicial;

  const GinevSplashScreen({super.key, this.usuarioInicial});

  @override
  State createState() => _GinevSplashScreenState();
}

class _GinevSplashScreenState extends State<GinevSplashScreen>
    with SingleTickerProviderStateMixin {
  static const Color _brandColor = Color(0xFF4A0E2E);

  static const String _assetLogoWhite = 'assets/icon/Gdegineavppwhite.png';
  static const String _assetLogoColor = 'assets/icon/Gdegineavppcolor.png';

  late final AnimationController _controller;

  late final Animation _liquidProgress;
  late final Animation _whiteLogoReveal;
  late final Animation _whiteLogoScale;
  late final Animation _artisticFlipProgress;
  late final Animation _splitTextProgress;

  bool _navego = false;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3400),
    );

    _liquidProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.42, curve: Curves.easeInOutCubic),
    );

    _whiteLogoReveal = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.18, 0.46, curve: Curves.easeOutCubic),
    );

    _whiteLogoScale = Tween(begin: 0.88, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.18, 0.48, curve: Curves.easeOutBack),
      ),
    );

    _artisticFlipProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.50, 0.68, curve: Curves.easeInOutCubic),
    );

    _splitTextProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.70, 0.92, curve: Curves.easeOutCubic),
    );

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        Future.delayed(const Duration(milliseconds: 220), _irSiguientePantalla);
      }
    });

    _controller.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    precacheImage(const AssetImage(_assetLogoWhite), context);
    precacheImage(const AssetImage(_assetLogoColor), context);
  }

  Future _irSiguientePantalla() async {
    if (_navego || !mounted) return;
    _navego = true;

    Map? sesion = widget.usuarioInicial;
    sesion ??= await ApiService.obtenerUsuarioGuardado();

    if (!kIsWeb) {
      try {
        final hayRed = await ConnectivityService.instance
            .verificarConexionReal()
            .timeout(const Duration(seconds: 2), onTimeout: () => false);
        if (sesion != null && hayRed) {
          unawaited(OfflineSyncService.instance.sincronizarTodoPendiente());
        }
      } catch (_) {}
    }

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
        transitionDuration: const Duration(milliseconds: 320),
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
      body: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final double liquid = (_liquidProgress.value as num).toDouble();
          final double whiteReveal = (_whiteLogoReveal.value as num).toDouble();
          final double whiteScale = (_whiteLogoScale.value as num).toDouble();
          final double flip = (_artisticFlipProgress.value as num).toDouble();
          final double split = (_splitTextProgress.value as num).toDouble();

          const double maxTextBlockWidth = 166.0;
          final double currentTextBlockWidth = maxTextBlockWidth * split;

          return Stack(
            fit: StackFit.expand,
            children: [
              Container(color: Colors.white),
              if (flip < 1.0)
                CustomPaint(
                  painter: _LiquidFillPainter(
                    progress: liquid,
                    wavePhase: _controller.value * 2 * math.pi * 3.0,
                    color: _brandColor,
                  ),
                ),
              if (flip > 0.0)
                ClipPath(
                  clipper: _RadialRevealClipper(progress: flip),
                  child: Container(color: Colors.white),
                ),
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 78,
                        height: 78,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            if (flip < 1.0)
                              Opacity(
                                opacity: (whiteReveal * (1.0 - flip))
                                    .clamp(0.0, 1.0),
                                child: Transform.scale(
                                  scale: whiteScale,
                                  child: ClipRect(
                                    clipper: _BottomUpRevealClipper(
                                      revealFactor: whiteReveal,
                                    ),
                                    child: Image.asset(
                                      _assetLogoWhite,
                                      width: 78,
                                      height: 78,
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                ),
                              ),
                            if (flip > 0.0)
                              Opacity(
                                opacity: flip.clamp(0.0, 1.0),
                                child: Transform.scale(
                                  scale: 0.94 + (0.06 * flip),
                                  child: Image.asset(
                                    _assetLogoColor,
                                    width: 78,
                                    height: 78,
                                    fit: BoxFit.contain,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      ClipRect(
                        child: SizedBox(
                          width: currentTextBlockWidth,
                          child: Opacity(
                            opacity: ((split - 0.15) / 0.85).clamp(0.0, 1.0),
                            child: Transform.translate(
                              offset: Offset((1.0 - split) * -18.0, 0.0),
                              child: Padding(
                                padding: const EdgeInsets.only(left: 4),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: RichText(
                                    maxLines: 1,
                                    softWrap: false,
                                    text: const TextSpan(
                                      style: TextStyle(
                                        fontSize: 32,
                                        color: _brandColor,
                                        letterSpacing: 1.2,
                                        height: 1.0,
                                      ),
                                      children: [
                                        TextSpan(
                                          text: 'INEV',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        TextSpan(
                                          text: 'APP',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w300,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _LiquidFillPainter extends CustomPainter {
  final double progress;
  final double wavePhase;
  final Color color;

  _LiquidFillPainter({
    required this.progress,
    required this.wavePhase,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.0) return;

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    if (progress >= 1.0) {
      canvas.drawRect(Offset.zero & size, paint);
      return;
    }

    final double baseHeight =
        (size.height + 28.0) * (1.0 - progress) - 14.0;
    final double waveAmplitude =
        16.0 * math.sin(progress * math.pi).clamp(0.0, 1.0);

    final path = Path()..moveTo(0, size.height);
    path.lineTo(0, baseHeight);

    const int steps = 40;
    for (int i = 0; i <= steps; i++) {
      final double x = (size.width / steps) * i;
      final double normalizedX = (x / size.width) * 2 * math.pi;
      final double y = baseHeight +
          math.sin(normalizedX * 1.4 + wavePhase) * waveAmplitude +
          math.cos(normalizedX * 0.8 - wavePhase * 0.7) * (waveAmplitude * 0.45);
      path.lineTo(x, y);
    }

    path.lineTo(size.width, size.height);
    path.close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _LiquidFillPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.wavePhase != wavePhase ||
        oldDelegate.color != color;
  }
}

class _BottomUpRevealClipper extends CustomClipper<Rect> {
  final double revealFactor;

  _BottomUpRevealClipper({required this.revealFactor});

  @override
  Rect getClip(Size size) {
    final clamped = revealFactor.clamp(0.0, 1.0);
    final top = size.height * (1.0 - clamped);
    return Rect.fromLTRB(0, top, size.width, size.height);
  }

  @override
  bool shouldReclip(covariant _BottomUpRevealClipper oldClipper) {
    return oldClipper.revealFactor != revealFactor;
  }
}

class _RadialRevealClipper extends CustomClipper<Path> {
  final double progress;

  _RadialRevealClipper({required this.progress});

  @override
  Path getClip(Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius =
        math.sqrt(size.width * size.width + size.height * size.height) * 0.55;
    final radius = maxRadius * progress.clamp(0.0, 1.0);

    return Path()..addOval(Rect.fromCircle(center: center, radius: radius));
  }

  @override
  bool shouldReclip(covariant _RadialRevealClipper oldClipper) {
    return oldClipper.progress != progress;
  }
}
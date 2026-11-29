import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';

class AppThemeController extends ChangeNotifier {
  static final AppThemeController instance = AppThemeController._internal();
  AppThemeController._internal();

  // Valores por defecto sincronizados con la nueva identidad GinevApp
  Color primary = const Color(0xFFC2186B);
  Color primaryDark = const Color(0xFF4A0E2E);
  Color secondary = const Color(0xFFF45D5D);
  Color background = const Color(0xFFFDF6F8);
  Color surface = const Color(0xFFFFFFFF);
  Color textPrimary = const Color(0xFF2D1422);
  Color textSecondary = const Color(0xFF7A5C6B);
  Color borderSoft = const Color(0xFFF3D8E3);

  ThemeData? _themeDataCache;
  bool _cargandoTema = false;

  Color _hexToColor(String hex, Color fallback) {
    try {
      final limpio = hex.replaceAll('#', '').trim();
      if (limpio.length == 6) {
        return Color(int.parse('FF$limpio', radix: 16));
      }
    } catch (_) {}
    return fallback;
  }

  Future<void> cargarTemaDesdeApi() async {
    if (_cargandoTema) return;
    _cargandoTema = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      final cache = prefs.getString('app_theme_cache');
      if (cache != null) {
        final decoded = jsonDecode(cache);
        if (decoded is Map<String, dynamic>) {
          _aplicarMapaColores(decoded);
        }
      }

      final res = await http.get(Uri.parse('${ApiService.baseUrl}/configuracion/tema'));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data is Map && data['status'] == 'success' && data['tema'] is Map) {
          final temaMap = Map<String, dynamic>.from(data['tema'] as Map);
          await prefs.setString('app_theme_cache', jsonEncode(temaMap));
          _aplicarMapaColores(temaMap);
        }
      }
    } catch (_) {
    } finally {
      _cargandoTema = false;
    }
  }

  /// Aplica y guarda en caché local una paleta actualizada desde Master Admin
  Future<void> aplicarTemaEnVivo(Map<String, dynamic> temaMap) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('app_theme_cache', jsonEncode(temaMap));
    } catch (_) {}
    _aplicarMapaColores(temaMap);
  }

  void _aplicarMapaColores(Map<String, dynamic> mapa) {
    final nuevoPrimary = _hexToColor(mapa['theme_primary']?.toString() ?? '', primary);
    final nuevoPrimaryDark = _hexToColor(mapa['theme_primary_dark']?.toString() ?? '', primaryDark);
    final nuevoSecondary = _hexToColor(mapa['theme_secondary']?.toString() ?? '', secondary);
    final nuevoBackground = _hexToColor(mapa['theme_background']?.toString() ?? '', background);
    final nuevoSurface = _hexToColor(mapa['theme_surface']?.toString() ?? '', surface);
    final nuevoTextPrimary = _hexToColor(mapa['theme_text_primary']?.toString() ?? '', textPrimary);
    final nuevoTextSecondary =
        _hexToColor(mapa['theme_text_secondary']?.toString() ?? '', textSecondary);
    final nuevoBorderSoft = _hexToColor(mapa['theme_border_soft']?.toString() ?? '', borderSoft);

    final huboCambio = primary != nuevoPrimary ||
        primaryDark != nuevoPrimaryDark ||
        secondary != nuevoSecondary ||
        background != nuevoBackground ||
        surface != nuevoSurface ||
        textPrimary != nuevoTextPrimary ||
        textSecondary != nuevoTextSecondary ||
        borderSoft != nuevoBorderSoft;

    if (!huboCambio) return;

    primary = nuevoPrimary;
    primaryDark = nuevoPrimaryDark;
    secondary = nuevoSecondary;
    background = nuevoBackground;
    surface = nuevoSurface;
    textPrimary = nuevoTextPrimary;
    textSecondary = nuevoTextSecondary;
    borderSoft = nuevoBorderSoft;

    _themeDataCache = _generarThemeData();
    notifyListeners();
  }

  ThemeData _generarThemeData() {
    return ThemeData(
      useMaterial3: true,
      primaryColor: primary,
      scaffoldBackgroundColor: background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primary,
        primary: primary,
        secondary: secondary,
        surface: surface,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: borderSoft, width: 1),
        ),
      ),
    );
  }

  ThemeData construirThemeData() {
    _themeDataCache ??= _generarThemeData();
    return _themeDataCache!;
  }
}
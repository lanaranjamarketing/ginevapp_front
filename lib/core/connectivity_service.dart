import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ConnectivityService extends ChangeNotifier {
  ConnectivityService._();
  static final ConnectivityService instance = ConnectivityService._();

  final Connectivity _connectivity = Connectivity();
  StreamSubscription<List<ConnectivityResult>>? _subscription;

  bool _isOnline = true;
  bool get isOnline => _isOnline;
  bool get isOffline => !_isOnline;

  Future<void> inicializar() async {
    if (kIsWeb) {
      _isOnline = true;
      return;
    }

    await verificarConexionReal();

    _subscription?.cancel();
    _subscription = _connectivity.onConnectivityChanged.listen((resultados) async {
      final tieneInterfaz = resultados.any((r) => r != ConnectivityResult.none);
      if (!tieneInterfaz) {
        _actualizarEstado(false);
      } else {
        await verificarConexionReal();
      }
    });
  }

  Future<bool> verificarConexionReal() async {
    if (kIsWeb) {
      _actualizarEstado(true);
      return true;
    }

    try {
      final resultados = await _connectivity.checkConnectivity();
      final tieneInterfaz = resultados.any((r) => r != ConnectivityResult.none);
      if (!tieneInterfaz) {
        _actualizarEstado(false);
        return false;
      }

      final resp = await http
          .get(Uri.parse('https://api.ginevapp.com/api/catalogos'))
          .timeout(const Duration(seconds: 4));

      final conectado = resp.statusCode >= 200 && resp.statusCode < 500;
      _actualizarEstado(conectado);
      return conectado;
    } catch (_) {
      _actualizarEstado(false);
      return false;
    }
  }

  void _actualizarEstado(bool nuevoEstado) {
    if (_isOnline != nuevoEstado) {
      _isOnline = nuevoEstado;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
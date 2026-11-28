// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'package:flutter/material.dart';

class VisorDocumentoPdf {
  /// Abre un documento PDF o archivo adjunto en una nueva pestaña del navegador.
  static void abrirDocumento(BuildContext context, String url, {String? nombreDescarga}) {
    final limpio = url.trim();
    if (limpio.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('El documento aún no está disponible para descarga.'),
          backgroundColor: Colors.red.shade700,
        ),
      );
      return;
    }

    if (nombreDescarga != null && nombreDescarga.trim().isNotEmpty) {
      final anchor = html.AnchorElement(href: limpio)
        ..target = '_blank'
        ..download = nombreDescarga.trim();
      html.document.body?.append(anchor);
      anchor.click();
      anchor.remove();
      return;
    }

    html.window.open(limpio, '_blank');
  }
}
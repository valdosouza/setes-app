import 'package:flutter/material.dart';

/// Encapsula [CircularProgressIndicator] (decisão 11 — espelha o
/// custom_circular_progress_indicator do core de referência GestaoERPApps).
class SetesCircularProgressIndicator extends StatelessWidget {
  const SetesCircularProgressIndicator({this.strokeWidth = 4.0, this.color, super.key});

  final double strokeWidth;

  /// Cor do giro quando o fundo não é o da tela (ex.: dentro do botão verde
  /// do login). null = a do tema.
  final Color? color;

  @override
  Widget build(BuildContext context) =>
      Center(child: CircularProgressIndicator(strokeWidth: strokeWidth, color: color));
}

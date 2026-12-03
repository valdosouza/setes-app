import 'package:flutter/material.dart';

/// Encapsula [Icon] (decisão 11).
class SetesIcon extends StatelessWidget {
  const SetesIcon(this.icon, {this.size, this.color, super.key});

  final IconData? icon;
  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Icon(icon, size: size, color: color);
}

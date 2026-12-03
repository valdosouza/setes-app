import 'package:flutter/material.dart';

/// Encapsula [Badge] (decisão 11): o selo com número sobre um ícone.
class SetesBadge extends StatelessWidget {
  const SetesBadge({required this.label, required this.child, this.isLabelVisible = true, super.key});

  final String label;
  final Widget child;

  /// false esconde o selo e mantém o filho no lugar.
  final bool isLabelVisible;

  @override
  Widget build(BuildContext context) =>
      Badge(isLabelVisible: isLabelVisible, label: Text(label), child: child);
}

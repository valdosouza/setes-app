import 'package:flutter/material.dart';

/// Encapsula [Divider] (decisão 11).
class SetesDivider extends StatelessWidget {
  const SetesDivider({this.height, super.key});

  /// Altura do espaço que a linha ocupa (a linha fica no meio).
  final double? height;

  @override
  Widget build(BuildContext context) => Divider(height: height);
}

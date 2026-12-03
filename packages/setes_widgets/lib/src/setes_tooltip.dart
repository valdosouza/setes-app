import 'package:flutter/material.dart';

/// Encapsula [Tooltip] (decisão 11).
class SetesTooltip extends StatelessWidget {
  const SetesTooltip({required this.message, required this.child, super.key});

  final String message;
  final Widget child;

  @override
  Widget build(BuildContext context) => Tooltip(message: message, child: child);
}

import 'package:flutter/material.dart';

/// Encapsula [Chip] e, com [input], o [InputChip] (decisão 11).
class SetesChip extends StatelessWidget {
  const SetesChip({required this.label, this.onDeleted, this.input = false, super.key});

  final String label;
  final VoidCallback? onDeleted;

  /// true = [InputChip] (o critério de pesquisa que se remove no ×).
  final bool input;

  @override
  Widget build(BuildContext context) => input
      ? InputChip(label: Text(label), onDeleted: onDeleted)
      : Chip(label: Text(label), onDeleted: onDeleted);
}

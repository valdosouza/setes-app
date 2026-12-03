import 'package:flutter/material.dart';

/// Encapsula [FloatingActionButton] (decisão 11).
class SetesFloatingActionButton extends StatelessWidget {
  const SetesFloatingActionButton({
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.heroTag = _heroTagPadrao,
    super.key,
  });

  /// Marca "sem heroTag informado": o botão fica com a etiqueta padrão do
  /// Flutter. Informado (até `null`), vale o informado.
  static const Object _heroTagPadrao = Object();

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Object? heroTag;

  @override
  Widget build(BuildContext context) => identical(heroTag, _heroTagPadrao)
      ? FloatingActionButton(onPressed: onPressed, tooltip: tooltip, child: Icon(icon))
      : FloatingActionButton(
          onPressed: onPressed,
          tooltip: tooltip,
          heroTag: heroTag,
          child: Icon(icon),
        );
}

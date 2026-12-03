import 'package:flutter/material.dart';

/// Encapsula [PopupMenuButton] (decisão 11).
class SetesPopupMenuButton<T> extends StatelessWidget {
  const SetesPopupMenuButton({
    required this.itemBuilder,
    this.onSelected,
    this.tooltip,
    this.icon,
    this.child,
    super.key,
  });

  final PopupMenuItemBuilder<T> itemBuilder;
  final PopupMenuItemSelected<T>? onSelected;
  final String? tooltip;

  /// Ícone do botão; sem ele, vale o [child] (ou os três pontos do Flutter).
  final IconData? icon;
  final Widget? child;

  @override
  Widget build(BuildContext context) => PopupMenuButton<T>(
        itemBuilder: itemBuilder,
        onSelected: onSelected,
        tooltip: tooltip,
        icon: icon == null ? null : Icon(icon),
        child: child,
      );
}

/// Encapsula [PopupMenuItem] (decisão 11). Item de menu é entrada de menu
/// ([PopupMenuEntry]), por isso estende a classe do Flutter em vez de compor.
class SetesPopupMenuItem<T> extends PopupMenuItem<T> {
  const SetesPopupMenuItem({super.value, super.enabled, required super.child, super.key});
}

/// Encapsula [CheckedPopupMenuItem] (decisão 11).
class SetesCheckedPopupMenuItem<T> extends CheckedPopupMenuItem<T> {
  const SetesCheckedPopupMenuItem({super.value, super.checked, super.child, super.key});
}

/// Encapsula [PopupMenuDivider] (decisão 11).
class SetesPopupMenuDivider extends PopupMenuDivider {
  const SetesPopupMenuDivider({super.key});
}

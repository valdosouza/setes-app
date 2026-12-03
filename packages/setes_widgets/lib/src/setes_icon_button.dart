import 'package:flutter/material.dart';

import 'setes_badge.dart';

/// Encapsula [IconButton] (decisão 11).
class SetesIconButton extends StatelessWidget {
  const SetesIconButton({
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.color,
    this.iconSize,
    this.iconColor,
    this.badgeLabel,
    this.badgeVisible = true,
    super.key,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;

  /// Cor do ícone quando o fundo não é o da tela (ex.: o cabeçalho do menu
  /// lateral, na cor da barra). null = a do tema.
  final Color? color;

  /// Medida e cor do próprio ícone (vão no ícone, não no botão — como as
  /// telas faziam com `Icon(size:, color:)`).
  final double? iconSize;
  final Color? iconColor;

  /// Selo sobre o ícone (ex.: quantos critérios de pesquisa estão ativos);
  /// null = sem selo. [badgeVisible] false esconde o número e mantém o selo
  /// montado, como o `Badge(isLabelVisible:)`.
  final String? badgeLabel;
  final bool badgeVisible;

  @override
  Widget build(BuildContext context) {
    final Widget glyph = Icon(icon, size: iconSize, color: iconColor);
    return IconButton(
      icon: badgeLabel == null
          ? glyph
          : SetesBadge(label: badgeLabel!, isLabelVisible: badgeVisible, child: glyph),
      onPressed: onPressed,
      tooltip: tooltip,
      color: color,
    );
  }
}

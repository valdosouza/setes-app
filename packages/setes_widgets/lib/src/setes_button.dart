import 'package:flutter/material.dart';

import 'setes_circular_progress_indicator.dart';
import 'setes_text.dart';

enum SetesButtonKind { primary, secondary, text, filled }

/// Encapsula os botões do Material (decisão 11).
///
/// primary = [ElevatedButton], secondary = [OutlinedButton],
/// text = [TextButton], filled = [FilledButton]. O [icon] vale nos tipos
/// primary e text (o botão com ícone e rótulo).
class SetesButton extends StatelessWidget {
  const SetesButton({
    required this.label,
    required this.onPressed,
    this.kind = SetesButtonKind.primary,
    this.loading = false,
    this.icon,
    this.labelStyle,
    this.backgroundColor,
    this.foregroundColor,
    this.borderRadius,
    this.textStyle,
    this.loadingColor,
    this.loadingSize = 20,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final SetesButtonKind kind;
  final bool loading;
  final IconData? icon;

  /// Estilo do texto do rótulo (o [SetesText] de dentro do botão).
  final TextStyle? labelStyle;

  /// Cores, cantos e texto do botão quando a tela não usa os do tema (ex.:
  /// o ENTRAR verde das telas de acesso). null = os do tema.
  final Color? backgroundColor;
  final Color? foregroundColor;
  final double? borderRadius;
  final TextStyle? textStyle;

  /// Cor e medida do giro enquanto [loading]. null = a cor do tema.
  final Color? loadingColor;
  final double loadingSize;

  ButtonStyle? _style() {
    if (backgroundColor == null &&
        foregroundColor == null &&
        borderRadius == null &&
        textStyle == null) {
      return null;
    }
    final shape = borderRadius == null
        ? null
        : RoundedRectangleBorder(borderRadius: BorderRadius.circular(borderRadius!));
    switch (kind) {
      case SetesButtonKind.primary:
        return ElevatedButton.styleFrom(
            backgroundColor: backgroundColor,
            foregroundColor: foregroundColor,
            shape: shape,
            textStyle: textStyle);
      case SetesButtonKind.secondary:
        return OutlinedButton.styleFrom(
            backgroundColor: backgroundColor,
            foregroundColor: foregroundColor,
            shape: shape,
            textStyle: textStyle);
      case SetesButtonKind.text:
        return TextButton.styleFrom(
            backgroundColor: backgroundColor,
            foregroundColor: foregroundColor,
            shape: shape,
            textStyle: textStyle);
      case SetesButtonKind.filled:
        return FilledButton.styleFrom(
            backgroundColor: backgroundColor,
            foregroundColor: foregroundColor,
            shape: shape,
            textStyle: textStyle);
    }
  }

  @override
  Widget build(BuildContext context) {
    final Widget child = loading
        ? SizedBox(
            height: loadingSize,
            width: loadingSize,
            child: SetesCircularProgressIndicator(strokeWidth: 2, color: loadingColor))
        : SetesText(label, style: labelStyle);
    final VoidCallback? action = loading ? null : onPressed;
    final style = _style();

    switch (kind) {
      case SetesButtonKind.primary:
        return icon != null
            ? ElevatedButton.icon(onPressed: action, style: style, icon: Icon(icon), label: child)
            : ElevatedButton(onPressed: action, style: style, child: child);
      case SetesButtonKind.secondary:
        return OutlinedButton(onPressed: action, style: style, child: child);
      case SetesButtonKind.text:
        return icon != null
            ? TextButton.icon(onPressed: action, style: style, icon: Icon(icon), label: child)
            : TextButton(onPressed: action, style: style, child: child);
      case SetesButtonKind.filled:
        return FilledButton(onPressed: action, style: style, child: child);
    }
  }
}

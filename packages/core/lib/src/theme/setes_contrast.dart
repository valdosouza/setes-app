import 'dart:math' as math;

import 'package:flutter/painting.dart';

/// Régua de contraste do WCAG 2.2 (UX-CTR-01 e UX-CTR-02; passo UX.E2.P1).
///
/// A razão usa a luminância relativa do WCAG ([Color.computeLuminance]). Os
/// limites são os da regra, e não os do `textContrastGuideline` do
/// flutter_test, que trata 14 px em negrito como texto grande: pela regra,
/// texto grande é 24 px, ou 18,66 px (14 pt) em negrito.
class SetesContrast {
  const SetesContrast._();

  /// Texto comum (1.4.3).
  static const double text = 4.5;

  /// Texto grande (1.4.3).
  static const double largeText = 3.0;

  /// Ícone, borda e o que não é texto (1.4.11).
  static const double nonText = 3.0;

  /// Razão de contraste entre duas cores opacas, de 1 a 21; a mesma nos dois
  /// sentidos.
  static double ratio(Color a, Color b) {
    final double la = a.computeLuminance();
    final double lb = b.computeLuminance();
    return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
  }

  /// O mínimo que o texto neste estilo pede: 3,0 se for texto grande (24 px
  /// ou mais; ou 18,66 px ou mais com peso 700 ou mais), 4,5 em todo o resto,
  /// inclusive sem tamanho.
  static double minimumFor(TextStyle? style) {
    final double? size = style?.fontSize;
    if (size == null) return text;
    if (size >= 24) return largeText;
    final int weight = style?.fontWeight?.value ?? FontWeight.normal.value;
    if (size >= 18.66 && weight >= FontWeight.w700.value) return largeText;
    return text;
  }
}

import 'package:flutter/material.dart';

/// Encapsula [Card] (decisão 11).
class SetesCard extends StatelessWidget {
  const SetesCard({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    super.key,
  });

  final Widget child;

  /// Margem interna, entre a borda do cartão e o [child].
  final EdgeInsetsGeometry padding;

  /// Margem externa do cartão. null = a do tema (o padrão do [Card]).
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) =>
      Card(margin: margin, child: Padding(padding: padding, child: child));
}

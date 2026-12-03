import 'package:flutter/material.dart';

/// Encapsula [CircleAvatar] (decisão 11): o círculo da inicial ou do número
/// na frente do item de lista.
class SetesAvatar extends StatelessWidget {
  const SetesAvatar({this.child, this.radius, super.key});

  final Widget? child;
  final double? radius;

  @override
  Widget build(BuildContext context) => CircleAvatar(radius: radius, child: child);
}

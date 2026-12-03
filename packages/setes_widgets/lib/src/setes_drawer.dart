import 'package:flutter/material.dart';

/// Encapsula [Drawer] (decisão 11).
class SetesDrawer extends StatelessWidget {
  const SetesDrawer({this.child, super.key});

  final Widget? child;

  @override
  Widget build(BuildContext context) => Drawer(child: child);
}

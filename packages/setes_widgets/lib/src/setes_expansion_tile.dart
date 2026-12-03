import 'package:flutter/material.dart';

/// Encapsula [ExpansionTile] (decisão 11).
class SetesExpansionTile extends StatelessWidget {
  const SetesExpansionTile({
    required this.title,
    this.leading,
    this.children = const <Widget>[],
    super.key,
  });

  final Widget title;
  final Widget? leading;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) =>
      ExpansionTile(title: title, leading: leading, children: children);
}

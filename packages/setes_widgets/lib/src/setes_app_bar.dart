import 'package:flutter/material.dart';

/// Encapsula [AppBar] (decisão 11). Mede como o [AppBar] — a medida vem do
/// próprio [AppBar] de dentro, para a altura da barra do tema (o
/// `toolbarHeight` do modo compacto) continuar valendo no [Scaffold].
class SetesAppBar extends StatelessWidget implements PreferredSizeWidget {
  const SetesAppBar({
    this.title,
    this.actions,
    this.leading,
    this.automaticallyImplyLeading = true,
    this.bottom,
    super.key,
  });

  final Widget? title;
  final List<Widget>? actions;
  final Widget? leading;
  final bool automaticallyImplyLeading;
  final PreferredSizeWidget? bottom;

  AppBar get _bar => AppBar(
        title: title,
        actions: actions,
        leading: leading,
        automaticallyImplyLeading: automaticallyImplyLeading,
        bottom: bottom,
      );

  @override
  Size get preferredSize => _bar.preferredSize;

  @override
  Widget build(BuildContext context) => _bar;
}

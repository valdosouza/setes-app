import 'package:flutter/material.dart';

/// Encapsula [Tab] (decisão 11). É [PreferredSizeWidget] como o [Tab], para a
/// [SetesTabBar] medir a altura certa (texto, ícone ou os dois).
class SetesTab extends StatelessWidget implements PreferredSizeWidget {
  const SetesTab({this.text, this.icon, this.iconSize, this.child, super.key});

  final String? text;
  final IconData? icon;
  final double? iconSize;

  /// Conteúdo livre (ex.: o rótulo com o selo da aba); não vai com [text].
  final Widget? child;

  Tab get _tab => Tab(
        text: text,
        icon: icon == null ? null : Icon(icon, size: iconSize),
        child: child,
      );

  @override
  Size get preferredSize => _tab.preferredSize;

  @override
  Widget build(BuildContext context) => _tab;
}

/// Encapsula [TabBar] (decisão 11).
class SetesTabBar extends StatelessWidget implements PreferredSizeWidget {
  const SetesTabBar({
    required this.tabs,
    this.controller,
    this.isScrollable = false,
    this.tabAlignment,
    this.onTap,
    super.key,
  });

  final List<Widget> tabs;
  final TabController? controller;
  final bool isScrollable;
  final TabAlignment? tabAlignment;
  final ValueChanged<int>? onTap;

  TabBar get _bar => TabBar(
        tabs: tabs,
        controller: controller,
        isScrollable: isScrollable,
        tabAlignment: tabAlignment,
        onTap: onTap,
      );

  @override
  Size get preferredSize => _bar.preferredSize;

  @override
  Widget build(BuildContext context) => _bar;
}

/// Encapsula [TabBarView] (decisão 11).
class SetesTabBarView extends StatelessWidget {
  const SetesTabBarView({required this.children, this.controller, super.key});

  final List<Widget> children;
  final TabController? controller;

  @override
  Widget build(BuildContext context) =>
      TabBarView(controller: controller, children: children);
}

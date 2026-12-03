import 'package:flutter/material.dart';

/// Encapsula [Scaffold] (decisão 11).
class SetesScaffold extends StatelessWidget {
  const SetesScaffold({
    required this.body,
    this.appBar,
    this.appBarTitle,
    this.appBarTitleWidget,
    this.appBarActions,
    this.appBarLeading,
    this.drawer,
    this.floatingActionButton,
    this.backgroundColor,
    super.key,
  });

  final Widget body;

  /// A barra montada pela tela (o `SetesAppBar`). Vence [appBarTitle] e
  /// [appBarTitleWidget].
  final PreferredSizeWidget? appBar;
  final String? appBarTitle;

  /// Título que não é texto (ex.: a logomarca na barra do shell no celular).
  /// Vence [appBarTitle]. Sem os dois (e sem [appBar]), não há AppBar.
  final Widget? appBarTitleWidget;
  final List<Widget>? appBarActions;

  /// Ex.: logomarca da institution (decisão 16).
  final Widget? appBarLeading;
  final Widget? drawer;
  final Widget? floatingActionButton;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: appBar ??
            (appBarTitleWidget != null || appBarTitle != null
                ? AppBar(
                    title: appBarTitleWidget ?? Text(appBarTitle!),
                    actions: appBarActions,
                    leading: appBarLeading)
                : null),
        drawer: drawer,
        floatingActionButton: floatingActionButton,
        backgroundColor: backgroundColor,
        body: body,
      );
}

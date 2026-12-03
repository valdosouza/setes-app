import 'package:flutter/material.dart';

/// Encapsula [AlertDialog] (decisão 11): título, conteúdo e ações.
class SetesAlertDialog extends StatelessWidget {
  const SetesAlertDialog({this.title, this.content, this.actions, super.key});

  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) =>
      AlertDialog(title: title, content: content, actions: actions);
}

/// Encapsula [Dialog] (decisão 11): a moldura do diálogo com conteúdo livre.
class SetesDialog extends StatelessWidget {
  const SetesDialog({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => Dialog(child: child);
}

import 'package:flutter/material.dart';

import 'setes_text.dart';

/// Encapsula [CircleAvatar] (decisão 11): o círculo com a INICIAL de um tipo
/// na frente do item de lista (endereço "Residencial" → `R`).
///
/// Só para isso (`SETES-APP#3`): código, número de documento, número de
/// evento, parcela e posição da linha vão no [SetesRowCode], texto alinhado —
/// num círculo de tamanho fixo um código de tamanho variável não cabe
/// (`SETES-APP#2`). A peça não confere o conteúdo (o tipo é texto livre do
/// cliente); quem acusa a chamada que passa código ou número é a guarda do
/// design system no app (`apps/web/test/design_system_guard_test.dart`).
class SetesAvatar extends StatelessWidget {
  /// Mostra o 1º caractere de [label] como está; `?` quando vazio.
  const SetesAvatar.initial(this.label, {super.key});

  /// O nome do tipo (ex.: 'Residencial', 'Celular').
  final String label;

  @override
  Widget build(BuildContext context) =>
      CircleAvatar(child: SetesText(label.isNotEmpty ? label[0] : '?'));
}

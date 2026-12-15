import 'package:flutter/material.dart';

/// Painel de cartões das TELAS VINCULADAS (D-PR25, `prompt_modulo_products.md`
/// §10.1 e §10.5; PROD.E2.P4): os [LinkedCard]s lado a lado, quebrando linha
/// quando não cabem. Cada cartão tem no máximo [cardMaxWidth] — com o recuo de
/// 16 dos dois lados, cabe numa tela de 320 px sem rolagem lateral (UX-RSP-03).
///
/// Vai no `linkedPanel` da `RegisterFormShell`/`RegisterFormPage`, abaixo das
/// abas. Quais cartões entram e quando ficam desligados é de quem monta o
/// painel (ficha salva e sem edição pendente — §10.5 item 5). Lista vazia =
/// nada desenhado.
class LinkedPanel extends StatelessWidget {
  const LinkedPanel({required this.cards, super.key});

  /// Largura máxima de um cartão (escolha da ficha do PROD.E2.P4).
  static const double cardMaxWidth = 280;

  final List<Widget> cards;

  @override
  Widget build(BuildContext context) {
    if (cards.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final card in cards)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: cardMaxWidth),
              child: card,
            ),
        ],
      ),
    );
  }
}

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:setes_widgets/setes_widgets.dart';

/// Faixa da lista aberta por uma tela vinculada tipo C (D-PR25 §10.5 item 5;
/// PROD.E2.P4): diz de onde a lista veio e, com [onBack], leva de volta à
/// origem pelo botão "Voltar". Vai no `banner` da `RegisterSearchPage` — a
/// lista continua sem leading (contrato da fábrica).
class LinkedOriginBanner extends StatelessWidget {
  const LinkedOriginBanner({required this.text, this.onBack, super.key});

  /// O texto já traduzido (ex.: "Aberta a partir do produto 12").
  final String text;

  /// Volta à origem (o `returnTo` aceito); null = sem botão.
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          const SetesIcon(Icons.link, size: 16),
          const SizedBox(width: 8),
          Expanded(child: SetesText(text)),
          if (onBack != null)
            SetesButton(
              kind: SetesButtonKind.text,
              label: 'linked.back'.tr(),
              onPressed: onBack,
            ),
        ],
      );
}

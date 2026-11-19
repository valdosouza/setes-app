import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

/// Cartão do painel de vínculos (D-PR25, §10.1 e §10.5): ícone, título,
/// contagem e "Abrir". A regra "só com a ficha SALVA e sem edição pendente"
/// (§10.5 item 5) é de quem monta o painel — o cartão só obedece a
/// [enabled], mostrando o motivo quando desligado.
class LinkedCard extends StatelessWidget {
  const LinkedCard({
    required this.icon,
    required this.titleKey,
    required this.onOpen,
    this.count,
    this.enabled = true,
    super.key,
  });

  final IconData icon;

  /// Chave i18n do título (ex. `menu.interfaces.tax-rules`).
  final String titleKey;

  /// Quantos registros vinculados (`GET /api/<m>/:id/links`); null = "—".
  final int? count;

  final bool enabled;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(titleKey.tr(),
                      style: theme.textTheme.titleSmall,
                      overflow: TextOverflow.ellipsis),
                ),
                Text(count?.toString() ?? 'linked.noCount'.tr(),
                    style: theme.textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: 8),
            if (!enabled)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('linked.saveFirst'.tr(),
                    style: theme.textTheme.bodySmall),
              ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: enabled ? onOpen : null,
                child: Text('linked.open'.tr()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

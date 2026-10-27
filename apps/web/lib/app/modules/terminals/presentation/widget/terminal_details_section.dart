import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:setes_widgets/setes_widgets.dart';

import '../../domain/entity/terminal_entity.dart';

/// Seção do formulário de Terminal fora dos campos de texto da fábrica
/// (extraChildren): TIPO (servidor local × PDV — D-TM9), ATIVO e a situação
/// do PAREAMENTO, só leitura (D-TM11 — quem escreve o vínculo é o
/// setes-sync). Estado vive na página; aqui só apresentação + callbacks.
///
/// Regras que a tela antecipa (a API decide, com 409 tipado):
/// - terminal PAREADO não troca de tipo (A-TM3) — as opções ficam travadas;
/// - inativar um SERVIDOR LOCAL é o ato "encerrar a transição", não o
///   cadastro (D-TM10) — a tela avisa; a API recusa.
class TerminalDetailsSection extends StatelessWidget {
  const TerminalDetailsSection({
    required this.kind,
    required this.active,
    required this.paired,
    required this.onKindChanged,
    required this.onActiveChanged,
    this.pairedAtLabel,
    super.key,
  });

  /// [TerminalKind.localServer] | [TerminalKind.pdv].
  final String kind;
  final bool active;
  final bool paired;

  /// 'DD/MM/YYYY HH:MM' na hora do estabelecimento (null = livre).
  final String? pairedAtLabel;
  final ValueChanged<String> onKindChanged;
  final ValueChanged<bool> onActiveChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLocalServer = kind == TerminalKind.localServer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Tipo: travado quando pareado (A-TM3 — o perfil já foi semeado na base)
        IgnorePointer(
          ignoring: paired,
          child: Opacity(
            opacity: paired ? 0.6 : 1,
            child: SetesRadioGroup<String>(
              label: 'forms.terminal.kind'.tr(),
              value: kind,
              helperText: paired
                  ? 'forms.terminal.kindLocked'.tr()
                  : 'forms.terminal.kindHelp'.tr(),
              options: [
                for (final k in TerminalKind.values)
                  SetesRadioOption(
                      value: k, label: TerminalKind.labelKey(k).tr()),
              ],
              onChanged: (value) {
                if (value != null && !paired) onKindChanged(value);
              },
            ),
          ),
        ),
        const SizedBox(height: 12),
        SetesSwitch(
          label: 'forms.terminal.active'.tr(),
          subtitle: isLocalServer && active
              ? 'forms.terminal.activeLocalServerHint'.tr()
              : null,
          value: active,
          onChanged: onActiveChanged,
        ),
        const SizedBox(height: 12),
        // Pareamento — só leitura: o fato é escrito pelo setes-sync (D-TM11)
        InputDecorator(
          decoration: InputDecoration(
            labelText: 'forms.terminal.pairing'.tr(),
            border: const OutlineInputBorder(),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          ),
          child: Row(
            children: [
              Icon(paired ? Icons.link : Icons.link_off,
                  size: 18,
                  color: paired
                      ? theme.colorScheme.primary
                      : theme.colorScheme.outline),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  paired
                      ? 'forms.terminal.pairedAt'
                          .tr(args: [pairedAtLabel ?? ''])
                      : 'forms.terminal.free'.tr(),
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

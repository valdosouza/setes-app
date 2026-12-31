import 'package:core/core.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:setes_widgets/setes_widgets.dart';

/// O "Ordenar por" das listas (PAG.E2, `SETES-APP#52`): o campo, a direção e a
/// volta à ordem padrão. Apresentação pura — mostra a ordem que o bloc pediu
/// ([sort]) e avisa a escolha ([onChanged], null = ordem padrão).
///
/// Sem [options] (a API não ordena a lista, ou ainda não respondeu) não
/// aparece. Continua ligado enquanto a lista recarrega: desligar tiraria o
/// foco de quem usa o teclado.
class ListSortControl extends StatelessWidget {
  const ListSortControl({
    required this.options,
    required this.onChanged,
    this.sort,
    super.key,
  });

  final List<ListSortOption> options;
  final ListSort? sort;
  final ValueChanged<ListSort?> onChanged;

  /// O item "Ordem padrão" — valor próprio porque o campo trata null como
  /// "nada escolhido".
  static const _defaultKey = '';

  void _choose(String? key, String current) {
    if (key == null || key == current) return;
    onChanged(
        options.where((option) => option.key == key).firstOrNull?.initialSort);
  }

  @override
  Widget build(BuildContext context) {
    if (options.isEmpty) return const SizedBox.shrink();
    final labels = {
      _defaultKey: 'register.sortDefault'.tr(),
      for (final option in options) option.key: option.labelKey.tr(),
    };
    // ordem que esta lista não oferece (mais) = mostra a padrão
    final applied = labels.containsKey(sort?.key) ? sort : null;
    final current = applied?.key ?? _defaultKey;
    final ascending = applied?.direction == SortDirection.asc;
    return Row(
      children: [
        Expanded(
          child: SetesDropdown<String>(
            label: 'register.sortBy'.tr(),
            items: labels.keys.toList(),
            value: current,
            itemLabel: (key) => labels[key]!,
            onChanged: (key) => _choose(key, current),
          ),
        ),
        if (applied != null)
          SetesIconButton(
            icon: ascending ? Icons.arrow_upward : Icons.arrow_downward,
            tooltip: (ascending
                    ? 'register.sortAscending'
                    : 'register.sortDescending')
                .tr(),
            onPressed: () => onChanged(applied.reversed),
          ),
      ],
    );
  }
}

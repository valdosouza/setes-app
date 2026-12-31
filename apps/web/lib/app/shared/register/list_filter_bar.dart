import 'package:core/core.dart';
import 'package:flutter/material.dart';

import 'list_sort_control.dart';

/// O topo das listas: o filtro rápido e, quando a API oferece, o "Ordenar por"
/// (PAG.E2, `SETES-APP#52`). Usado pela fábrica de cadastros e, direto, pelas
/// telas de processo. A partir de [wideFrom] de largura DISPONÍVEL ficam na
/// mesma linha; abaixo disso a ordem vai para a linha de baixo.
class ListFilterBar extends StatefulWidget {
  const ListFilterBar({
    required this.filter,
    this.sort,
    this.sortOptions = const [],
    this.onSortChanged,
    super.key,
  });

  static const double wideFrom = 600;

  /// O campo do filtro, montado pela tela (o controlador é dela).
  final Widget filter;

  final ListSort? sort;
  final List<ListSortOption> sortOptions;

  /// null = a tela não ordena: só o filtro.
  final ValueChanged<ListSort?>? onSortChanged;

  @override
  State<ListFilterBar> createState() => _ListFilterBarState();
}

class _ListFilterBarState extends State<ListFilterBar> {
  // As chaves mantêm texto e foco quando a ordem aparece (1ª resposta da API)
  // ou quando a janela cruza a largura de quebra.
  final _filterKey = GlobalKey();
  final _sortKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final filter = KeyedSubtree(key: _filterKey, child: widget.filter);
    final onSortChanged = widget.onSortChanged;
    if (onSortChanged == null || widget.sortOptions.isEmpty) return filter;
    final sort = ListSortControl(
      key: _sortKey,
      options: widget.sortOptions,
      sort: widget.sort,
      onChanged: onSortChanged,
    );
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth >= ListFilterBar.wideFrom
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: filter),
                const SizedBox(width: 8),
                SizedBox(width: 300, child: sort),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [filter, const SizedBox(height: 12), sort],
            ),
    );
  }
}

import 'package:flutter/material.dart';

import 'setes_form_grid.dart';
import 'setes_list_tile.dart';
import 'setes_text.dart';

/// Tipo de uma coluna da [SetesDataList] (onda C da densidade — 2026-10-20).
///
/// O tipo decide o ALINHAMENTO e a largura relativa padrão — a tela diz o
/// que a célula é, nunca pixels: texto à esquerda, número/valor à direita,
/// data centralizada, situação (Ativo/Inativo…) à esquerda e estreita.
enum SetesColumnKind { text, number, date, status }

/// Descritor de uma coluna da tabela (só vale no modo tabela — no celular a
/// lista continua em itens de duas linhas e os rótulos não aparecem).
class SetesListColumn {
  const SetesListColumn(
    this.label, {
    this.kind = SetesColumnKind.text,
    this.flex,
  });

  /// Rótulo JÁ traduzido do cabeçalho.
  final String label;
  final SetesColumnKind kind;

  /// Largura relativa (flex). null = padrão do [kind]: texto 3, os demais 1.
  final int? flex;

  TextAlign get align => switch (kind) {
        SetesColumnKind.number => TextAlign.end,
        SetesColumnKind.date => TextAlign.center,
        _ => TextAlign.start,
      };

  int get effectiveFlex => flex ?? (kind == SetesColumnKind.text ? 3 : 1);
}

/// Lista de registros que vira TABELA no desktop e continua ITEM no celular
/// (onda C da densidade — `prompt_densidade_layout_web.md` §5, item 3).
///
/// A tela entrega as células de cada linha como texto ([cellsOf]) e a peça
/// decide a forma pela largura DISPONÍVEL (`LayoutBuilder`, nunca a janela):
/// - **≥ [tableMinWidth]** (840 px — a faixa "expandida" do Material 3, o
///   mesmo corte do menu ao lado, D-DL7): cabeçalho com os rótulos de
///   [columns] (quando declaradas) e UMA linha de [rowHeight] por registro,
///   cada célula numa coluna alinhada pelo tipo;
/// - **abaixo**: o item de duas linhas de sempre (`SetesListTile` com o
///   `CircleAvatar` do código, 1ª célula como título e as demais no
///   subtítulo separadas por " · ").
///
/// Sem [columns] a tabela não tem cabeçalho e as colunas saem da maior
/// linha da página (a 1ª célula com o dobro… — flex 3, as demais 2); com
/// [columns], célula que sobra entra na última coluna e célula que falta
/// fica vazia. Nada da lógica da tela muda: seleção, toque e paginação são
/// do dono — a peça só desenha.
///
/// ⚠️ Precisa de ALTURA limitada (dentro de um `Expanded`/`SizedBox`): rola
/// por conta própria, como o `ListView` que substitui.
class SetesDataList<T> extends StatelessWidget {
  const SetesDataList({
    required this.items,
    required this.cellsOf,
    this.columns,
    this.codeOf,
    this.codeLabel,
    this.subtitleOf,
    this.trailingOf,
    this.trailingLabel,
    this.trailingFlex = 2,
    this.onTap,
    this.isSelected,
    this.onToggle,
    this.canToggle,
    this.tableMinWidth = SetesFormGrid.expandedBreakpoint,
    super.key,
  });

  /// Altura de uma linha da tabela (D-DL1: densidade compacta do desktop).
  static const double rowHeight = 36;
  static const double headerHeight = 32;

  /// Larguras fixas das colunas auxiliares da tabela.
  static const double codeWidth = 64;
  static const double checkboxWidth = 40;
  static const double cellSpacing = 12;
  static const EdgeInsets rowPadding = EdgeInsets.symmetric(horizontal: 8);

  final List<T> items;

  /// Células de cada registro, na ordem das colunas. No celular a 1ª é o
  /// título e as demais (não vazias) formam o subtítulo.
  final List<String> Function(T item) cellsOf;

  /// Colunas da tabela (rótulo + tipo). null = tabela sem cabeçalho.
  final List<SetesListColumn>? columns;

  /// Código do registro: `CircleAvatar` no celular; coluna estreita à
  /// direita na tabela. null = sem código.
  final String Function(T item)? codeOf;

  /// Rótulo (traduzido) da coluna do código no cabeçalho.
  final String? codeLabel;

  /// Subtítulo do item no CELULAR, quando a tela quer uma frase própria em
  /// vez das células unidas por " · " (ex.: "Itens: 3 · Total: R$ 10,00").
  final String? Function(T item)? subtitleOf;

  /// Widget no fim da linha (ex.: selo de situação). Na tabela ocupa a
  /// última coluna (flex [trailingFlex], alinhado à direita).
  final Widget? Function(T item)? trailingOf;
  final String? trailingLabel;
  final int trailingFlex;

  /// Toque na linha. null = linha sem ação (sem privilégio de visualizar).
  final void Function(T item)? onTap;

  /// Linha marcada (destaque + caixa de seleção marcada).
  final bool Function(T item)? isSelected;

  /// Com [onToggle] a lista ganha a caixa de seleção (lote); [canToggle]
  /// decide por linha (padrão: todas).
  final void Function(T item)? onToggle;
  final bool Function(T item)? canToggle;

  /// Largura disponível a partir da qual a lista vira tabela.
  final double tableMinWidth;

  bool get _selectable => onToggle != null;

  bool _selectableRow(T item) => _selectable && (canToggle?.call(item) ?? true);

  bool _selected(T item) => isSelected?.call(item) ?? false;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final table = width.isFinite && width >= tableMinWidth;
          return table ? _buildTable(context) : _buildTiles(context);
        },
      );

  // -------------------------------------------------------------------
  // Celular: o item de duas linhas de sempre
  // -------------------------------------------------------------------

  Widget _buildTiles(BuildContext context) => ListView.separated(
        itemCount: items.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final item = items[index];
          final cells = cellsOf(item);
          final code = codeOf?.call(item);
          final avatar =
              code == null ? null : CircleAvatar(child: SetesText(code));
          final leading = _selectableRow(item)
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Checkbox(
                      value: _selected(item),
                      onChanged: (_) => onToggle!(item),
                    ),
                    if (avatar != null) avatar,
                  ],
                )
              : avatar;
          final subtitle = subtitleOf?.call(item) ??
              cells.skip(1).where((cell) => cell.isNotEmpty).join(' · ');
          return SetesListTile(
            leading: leading,
            title: SetesText(cells.isNotEmpty ? cells.first : ''),
            subtitle: subtitle.isEmpty ? null : SetesText(subtitle),
            trailing: trailingOf?.call(item),
            selected: _selected(item),
            onTap: onTap == null ? null : () => onTap!(item),
          );
        },
      );

  // -------------------------------------------------------------------
  // Desktop: tabela
  // -------------------------------------------------------------------

  List<_ColumnSpec> _specs(List<List<String>> rows) {
    final declared = columns;
    if (declared != null) {
      return [
        for (final column in declared)
          _ColumnSpec(
            label: column.label,
            align: column.align,
            flex: column.effectiveFlex,
          ),
      ];
    }
    var count = 0;
    for (final row in rows) {
      if (row.length > count) count = row.length;
    }
    return [
      for (var i = 0; i < count; i++)
        _ColumnSpec(label: '', align: TextAlign.start, flex: i == 0 ? 3 : 2),
    ];
  }

  /// Célula [index] da linha: com colunas declaradas, o que sobra entra na
  /// última e o que falta fica vazio.
  static String _cellAt(List<String> row, int index, int count) {
    if (index >= row.length) return '';
    if (index == count - 1 && row.length > count) {
      return row.sublist(index).where((cell) => cell.isNotEmpty).join(' · ');
    }
    return row[index];
  }

  Widget _buildTable(BuildContext context) {
    final rows = [for (final item in items) cellsOf(item)];
    final specs = _specs(rows);
    final theme = Theme.of(context);
    final showHeader = columns != null;
    final hasTrailing = trailingOf != null;
    final hasCode = codeOf != null;

    return Column(
      children: [
        if (showHeader) ...[
          SizedBox(
            height: headerHeight,
            child: Padding(
              padding: rowPadding,
              child: _buildCells(
                context,
                specs: specs,
                leading: _selectable ? const SizedBox(width: checkboxWidth) : null,
                code: hasCode ? (codeLabel ?? '') : null,
                cells: [for (final spec in specs) spec.label],
                trailing: hasTrailing
                    ? Text(
                        trailingLabel ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                      )
                    : null,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          const Divider(height: 1),
        ],
        Expanded(
          child: ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final item = items[index];
              final selected = _selected(item);
              Widget? leading;
              if (_selectable) {
                leading = SizedBox(
                  width: checkboxWidth,
                  child: _selectableRow(item)
                      ? Checkbox(
                          value: selected,
                          onChanged: (_) => onToggle!(item),
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                        )
                      : null,
                );
              }
              final trailing = hasTrailing ? trailingOf!(item) : null;
              return InkWell(
                onTap: onTap == null ? null : () => onTap!(item),
                child: Container(
                  height: rowHeight,
                  padding: rowPadding,
                  color: selected
                      ? theme.colorScheme.primary.withValues(alpha: 0.08)
                      : null,
                  child: _buildCells(
                    context,
                    specs: specs,
                    leading: leading,
                    code: hasCode ? codeOf!(item) : null,
                    cells: [
                      for (var i = 0; i < specs.length; i++)
                        _cellAt(rows[index], i, specs.length),
                    ],
                    trailing: hasTrailing
                        ? Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: trailing ?? const SizedBox.shrink(),
                          )
                        : null,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  /// Uma linha da tabela (cabeçalho ou registro): caixa de seleção, código,
  /// as células nas colunas e o widget do fim — sempre nas MESMAS larguras,
  /// para o cabeçalho alinhar com as linhas.
  Widget _buildCells(
    BuildContext context, {
    required List<_ColumnSpec> specs,
    required List<String> cells,
    required Widget? leading,
    required String? code,
    required Widget? trailing,
    required TextStyle? style,
  }) =>
      Row(
        children: [
          if (leading != null) ...[leading, const SizedBox(width: cellSpacing)],
          if (code != null) ...[
            SizedBox(
              width: codeWidth,
              child: Text(
                code,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: style,
              ),
            ),
            const SizedBox(width: cellSpacing),
          ],
          for (final (index, spec) in specs.indexed) ...[
            if (index > 0) const SizedBox(width: cellSpacing),
            Expanded(
              flex: spec.flex,
              child: Text(
                cells[index],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: spec.align,
                style: style,
              ),
            ),
          ],
          if (trailing != null) ...[
            const SizedBox(width: cellSpacing),
            // O widget do fim cabe na linha de 36 px: texto dele em UMA linha
            // com reticências (um selo longo numa coluna estreita quebrava em
            // duas linhas e estourava a altura — gate adversarial).
            Expanded(
              flex: trailingFlex,
              child: DefaultTextStyle.merge(
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                child: trailing,
              ),
            ),
          ],
        ],
      );
}

class _ColumnSpec {
  const _ColumnSpec({
    required this.label,
    required this.align,
    required this.flex,
  });

  final String label;
  final TextAlign align;
  final int flex;
}

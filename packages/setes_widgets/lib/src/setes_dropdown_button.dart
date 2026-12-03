import 'package:flutter/material.dart';

/// Encapsula [DropdownButton] (decisão 11): a lista enxuta, sem rótulo nem
/// borda (ex.: itens por página na barra de paginação). O campo de
/// formulário é o [SetesDropdown].
class SetesDropdownButton<T> extends StatelessWidget {
  const SetesDropdownButton({
    required this.items,
    required this.onChanged,
    this.value,
    this.itemLabel,
    super.key,
  });

  final List<T> items;
  final T? value;
  final ValueChanged<T?>? onChanged;
  final String Function(T item)? itemLabel;

  @override
  Widget build(BuildContext context) => DropdownButton<T>(
        value: value,
        underline: const SizedBox.shrink(),
        items: [
          for (final item in items)
            DropdownMenuItem<T>(value: item, child: Text(itemLabel?.call(item) ?? '$item')),
        ],
        onChanged: onChanged,
      );
}

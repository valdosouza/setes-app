import 'package:flutter/material.dart';

/// Encapsula [DropdownButtonFormField] (decisão 11) — seleção de opção
/// única em domínio pequeno (ex.: filtro por módulo/grupo em listas).
/// Para FK/domínio grande use SetesLookupField (lista de apoio filtrável).
///
/// Em formulário: [enabled] false trava a escolha (o valor segue visível);
/// [validator], [focusNode] e [fieldKey] ligam o campo à marca e ao foco da
/// pendência, como no SetesTextField.
class SetesDropdown<T> extends StatelessWidget {
  const SetesDropdown({
    required this.label,
    required this.items,
    required this.onChanged,
    this.value,
    this.itemLabel,
    this.enabled = true,
    this.validator,
    this.focusNode,
    this.fieldKey,
    this.outlined = true,
    this.isExpanded = true,
    super.key,
  });

  final String label;
  final T? value;
  final List<T> items;
  final ValueChanged<T?> onChanged;

  /// Texto exibido por item (default: toString).
  final String Function(T item)? itemLabel;

  /// false = só leitura: mostra o valor e não abre a lista.
  final bool enabled;

  final String? Function(T? value)? validator;
  final FocusNode? focusNode;

  /// Chave do FormField — marca só este campo na pendência.
  final GlobalKey<FormFieldState<T>>? fieldKey;

  /// Borda em volta do campo (padrão). false = o sublinhado do tema.
  final bool outlined;

  /// Lista na largura toda (padrão). false = na largura do maior item.
  final bool isExpanded;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<T>(
        key: fieldKey,
        initialValue: value,
        isExpanded: isExpanded,
        focusNode: focusNode,
        validator: validator,
        // Escolheu, revalida: a marca da pendência some sem esperar o salvar.
        autovalidateMode:
            validator == null ? null : AutovalidateMode.onUserInteraction,
        decoration: InputDecoration(
          labelText: label,
          border: outlined ? const OutlineInputBorder() : null,
        ),
        items: [
          for (final item in items)
            DropdownMenuItem<T>(
              value: item,
              child: Text(
                itemLabel?.call(item) ?? '$item',
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: enabled ? onChanged : null,
      );
}

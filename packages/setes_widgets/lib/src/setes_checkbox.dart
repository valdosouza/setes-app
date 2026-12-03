import 'package:flutter/material.dart';

/// Encapsula [CheckboxListTile] (decisão 11) — usado na tela de escolha de
/// estabelecimento (marcar padrão — decisão 15) e nos privilégios do usuário.
///
/// [SetesCheckbox.box] é a caixa sozinha ([Checkbox]), sem rótulo: a marca na
/// frente do item de lista e o "lembrar" do login, com as cores da tela.
class SetesCheckbox extends StatelessWidget {
  const SetesCheckbox({
    required this.label,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    super.key,
  })  : _box = false,
        checkColor = null,
        side = null,
        fillColor = null;

  const SetesCheckbox.box({
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.checkColor,
    this.side,
    this.fillColor,
    super.key,
  })  : _box = true,
        label = '';

  /// Rótulo da linha; vazio na [SetesCheckbox.box], que não tem rótulo.
  final String label;

  /// true = a caixa sozinha ([SetesCheckbox.box]).
  final bool _box;
  final bool value;
  final ValueChanged<bool?> onChanged;

  /// false = somente leitura (ex.: obrigatoriedade técnica travada no
  /// painel de campos configuráveis — o cliente vê, mas não altera).
  final bool enabled;

  /// Cores e borda da caixa quando a tela não usa as do tema (só na
  /// [SetesCheckbox.box]; ex.: a caixa branca do login).
  final Color? checkColor;
  final BorderSide? side;
  final WidgetStateProperty<Color?>? fillColor;

  @override
  Widget build(BuildContext context) => _box
      ? Checkbox(
          value: value,
          onChanged: enabled ? onChanged : null,
          checkColor: checkColor,
          side: side,
          fillColor: fillColor,
        )
      : CheckboxListTile(
          title: Text(label),
          value: value,
          onChanged: enabled ? onChanged : null,
          controlAffinity: ListTileControlAffinity.leading,
          dense: true,
        );
}

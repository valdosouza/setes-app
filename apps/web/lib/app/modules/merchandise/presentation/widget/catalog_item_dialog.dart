import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:setes_widgets/setes_widgets.dart';

/// Resultado do diálogo: descrição + abreviação (null = em branco).
class CatalogItemDraft {
  const CatalogItemDraft(this.description, this.abbreviation);

  final String description;
  final String? abbreviation;
}

/// "Criar na hora" de UNIDADE DE MEDIDA e EMBALAGEM (D-PR28; decisão do
/// Valdo em 2026-11-20 na ficha do PROD.E2.P2: diálogo de 2 campos). A
/// descrição chega do filtro da lista de apoio; a abreviação é escolhida
/// por quem cria — na medida ela é OBRIGATÓRIA (1 a 5 — D-PR35; é o
/// uCom/uTrib da NF-e), na embalagem opcional (até 3). Mesmos limites do
/// `measureItemDto`/`packageItemDto` da API. null = cancelado.
Future<CatalogItemDraft?> showCatalogItemDialog(
  BuildContext context, {
  required String title,
  required String description,
  required int abbreviationMax,
  required bool abbreviationRequired,
  required String abbreviationHint,
}) =>
    showDialog<CatalogItemDraft>(
      context: context,
      builder: (_) => _CatalogItemDialog(
        title: title,
        description: description,
        abbreviationMax: abbreviationMax,
        abbreviationRequired: abbreviationRequired,
        abbreviationHint: abbreviationHint,
      ),
    );

class _CatalogItemDialog extends StatefulWidget {
  const _CatalogItemDialog({
    required this.title,
    required this.description,
    required this.abbreviationMax,
    required this.abbreviationRequired,
    required this.abbreviationHint,
  });

  final String title;
  final String description;
  final int abbreviationMax;
  final bool abbreviationRequired;
  final String abbreviationHint;

  @override
  State<_CatalogItemDialog> createState() => _CatalogItemDialogState();
}

class _CatalogItemDialogState extends State<_CatalogItemDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _description = TextEditingController(text: widget.description);
  final _abbreviation = TextEditingController();

  @override
  void dispose() {
    _description.dispose();
    _abbreviation.dispose();
    super.dispose();
  }

  String? _validateDescription(String? value) =>
      (value?.trim() ?? '').isEmpty
          ? 'register.requiredField'
              .tr(args: ['forms.merchandise.description'.tr()])
          : null;

  String? _validateAbbreviation(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) {
      return widget.abbreviationRequired
          ? 'register.requiredField'
              .tr(args: ['forms.merchandise.abbreviation'.tr()])
          : null;
    }
    return text.length > widget.abbreviationMax
        ? 'forms.merchandise.abbreviationTooLong'
            .tr(args: ['${widget.abbreviationMax}'])
        : null;
  }

  void _confirm() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final abbreviation = _abbreviation.text.trim();
    Navigator.of(context).pop(CatalogItemDraft(
      _description.text.trim(),
      abbreviation.isEmpty ? null : abbreviation,
    ));
  }

  @override
  Widget build(BuildContext context) => SetesAlertDialog(
        title: SetesText(widget.title),
        content: SizedBox(
          width: 420,
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SetesTextField(
                  label: 'forms.merchandise.description'.tr(),
                  controller: _description,
                  validator: _validateDescription,
                  inputFormatters: [LengthLimitingTextInputFormatter(100)],
                ),
                const SizedBox(height: 16),
                SetesTextField(
                  key: const ValueKey('catalog-item-abbreviation'),
                  label: 'forms.merchandise.abbreviation'.tr(),
                  hint: widget.abbreviationHint,
                  controller: _abbreviation,
                  autofocus: true,
                  validator: _validateAbbreviation,
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(widget.abbreviationMax),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: [
          SetesButton(
            kind: SetesButtonKind.text,
            label: 'register.cancel'.tr(),
            onPressed: () => Navigator.of(context).pop(),
          ),
          SetesButton(
            key: const ValueKey('catalog-item-confirm'),
            kind: SetesButtonKind.filled,
            label: 'register.save'.tr(),
            onPressed: _confirm,
          ),
        ],
      );
}

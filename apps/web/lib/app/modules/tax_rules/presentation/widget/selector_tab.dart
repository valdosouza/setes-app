import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:setes_widgets/setes_widgets.dart';

import '../../../../shared/lookup/datasource/state_lookup_datasource.dart';
import '../../../../shared/lookup/entity/state_lookup_entity.dart';
import '../../domain/entity/tax_rule_catalogs.dart';
import '../../domain/entity/tax_rule_draft.dart';

/// Assinatura da busca de CFOPs por ALÇADA (rodada 2026-09-01) — resolvida
/// na API (sentido + UF do destinatário → 1º dígito; UF do emitente é do
/// servidor).
typedef CfopSearch = Future<List<CatalogEntry>> Function({
  required String direction,
  int? stateId,
  required String filter,
});

/// Ganchos de foco/marcação dos campos de texto da aba Seletor (mecânica
/// uma-pendência R3 e fields[] do servidor — Framework de Mensagens).
class SelectorTabHooks {
  final ncmFocus = FocusNode();
  final ncmKey = GlobalKey<FormFieldState<String>>();

  void dispose() {
    ncmFocus.dispose();
  }
}

/// Aba "Seletor" — QUANDO a regra vale (decisão 1 da fase): origem,
/// finalidade, flags do destinatário e recortes opcionais (NCM, produto,
/// cliente, estado, CFOP, sentido). Campo vazio = CORINGA (a regra casa
/// com qualquer valor). Edita a fatia [TaxRuleSelectorData] do draft —
/// contrato value + onChanged (o draft vive no bloc do módulo).
class SelectorTab extends StatefulWidget {
  const SelectorTab({
    required this.value,
    required this.onChanged,
    required this.stateLookup,
    required this.searchCfops,
    required this.hooks,
    super.key,
  });

  final TaxRuleSelectorData value;
  final ValueChanged<TaxRuleSelectorData> onChanged;
  final StateLookupDatasource stateLookup;
  final CfopSearch searchCfops;
  final SelectorTabHooks hooks;

  @override
  State<SelectorTab> createState() => _SelectorTabState();
}

class _SelectorTabState extends State<SelectorTab> {
  late final TextEditingController _ncm;
  late final TextEditingController _product;
  late final TextEditingController _entity;

  @override
  void initState() {
    super.initState();
    final v = widget.value;
    _ncm = TextEditingController(text: v.ncm);
    _product = TextEditingController(text: v.productId);
    _entity = TextEditingController(text: v.entityId);
  }

  @override
  void dispose() {
    _ncm.dispose();
    _product.dispose();
    _entity.dispose();
    super.dispose();
  }

  void _emit(TaxRuleSelectorData updated) => widget.onChanged(updated);

  Future<void> _pickState() async {
    final picked = await showSetesLookup<StateLookup>(
      context: context,
      title: 'lookup.states'.tr(),
      filterHint: 'register.filterHint'.tr(),
      emptyText: 'register.emptyList'.tr(),
      onSearch: widget.stateLookup.list,
      itemId: (s) => s.id,
      itemLabel: (s) => '${s.abbreviation ?? ''} · ${s.name ?? ''}',
    );
    if (picked != null) {
      // UF mudou = alçada mudou — CFOP escolhido deixa de valer (sequência
      // de preenchimento: estado → sentido → CFOP).
      _emit(widget.value.copyWith(
        stateId: () => picked.id,
        stateName: picked.name ?? '',
        cfopId: '',
      ));
    }
  }

  /// Lookup de CFOP por ALÇADA: a lista vem da API já filtrada pelo 1º
  /// dígito (sentido + UF do destinatário; UF do emitente é do servidor).
  Future<void> _pickCfop() async {
    final v = widget.value;
    final picked = await showSetesLookup<CatalogEntry>(
      context: context,
      title: 'forms.taxRules.cfopLookupTitle'.tr(),
      filterHint: 'register.filterHint'.tr(),
      emptyText: 'register.emptyList'.tr(),
      onSearch: (filter) => widget.searchCfops(
        direction: v.direction,
        stateId: v.stateId,
        filter: filter,
      ),
      itemId: (c) => int.tryParse(c.id) ?? 0,
      itemLabel: (c) => c.label,
    );
    if (picked != null) {
      _emit(v.copyWith(cfopId: picked.id));
    }
  }

  List<SetesRadioOption<String>> get _yesNo => [
        SetesRadioOption(value: 'S', label: 'register.yes'.tr()),
        SetesRadioOption(value: 'N', label: 'register.no'.tr()),
      ];

  /// Inline SÓ marca (a mensagem do dialog é da pendency — R3).
  String? _ncmValidator(String? text) {
    final t = (text ?? '').trim();
    if (t.isEmpty) return null;
    return RegExp(r'^\d{2,8}$').hasMatch(t)
        ? null
        : 'forms.taxRules.ncmInvalid'.tr();
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.value;
    final hooks = widget.hooks;

    // Grade responsiva (densidade, 2026-10-20): origem (descrições longas)
    // em meia linha, listas/combos curtos em um terço, códigos (NCM,
    // produto, cliente, CFOP) em um quarto, radios na linha inteira.
    SetesFormGridItem field(Widget child,
            {SetesFieldSize size = SetesFieldSize.large}) =>
        SetesFormGridItem(size: size, child: child);
    const small = SetesFieldSize.small;
    const medium = SetesFieldSize.medium;
    const full = SetesFieldSize.full;

    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SetesFormGrid(items: [
            // Origem da mercadoria (tabela A da NF-e — match exato)
            field(SetesDropdown<String>(
              label: 'forms.taxRules.origin'.tr(),
              value: v.origin,
              items: const ['0', '1', '2', '3', '4', '5', '6', '7', '8'],
              itemLabel: (code) => 'forms.taxRules.origin$code'.tr(),
              onChanged: (sel) => _emit(v.copyWith(origin: sel ?? '0')),
            )),
            // Finalidade da operação (0 = Outras/ajuste)
            field(SetesDropdown<String>(
              label: 'forms.taxRules.purpose'.tr(),
              value: v.purpose,
              items: const ['0', '1', '2', '3', '4', '5', '6', '7'],
              itemLabel: (code) => 'forms.taxRules.purpose$code'.tr(),
              onChanged: (sel) => _emit(v.copyWith(purpose: sel ?? '0')),
            ), size: medium),
            field(FocusTraversalOrder(
              order: const NumericFocusOrder(0),
              child: SetesTextField(
                label: 'forms.taxRules.ncm'.tr(),
                hint: 'forms.taxRules.wildcardHint'.tr(),
                controller: _ncm,
                focusNode: hooks.ncmFocus,
                fieldKey: hooks.ncmKey,
                keyboardType: TextInputType.number,
                validator: _ncmValidator,
                textInputAction: TextInputAction.next,
                onChanged: (t) => _emit(v.copyWith(ncm: t.trim())),
              ),
            ), size: small),
            // Produto/Cliente da regra: NUNCA editáveis aqui (decisão 38 —
            // RA-Q1): a especialização NASCE do cadastro de origem (produto/
            // cliente). Regra comum (vazio = coringa) não mostra os campos;
            // especialização exibe o código somente-leitura, como contexto.
            // Esses códigos são os critérios de DESEMPATE do motor (pickRule).
            if (v.productId.isNotEmpty)
              field(SetesTextField(
                label: 'forms.taxRules.product'.tr(),
                hint: 'forms.taxRules.originFilledHint'.tr(),
                controller: _product,
                readOnly: true,
              ), size: small),
            if (v.entityId.isNotEmpty)
              field(SetesTextField(
                label: 'forms.taxRules.entity'.tr(),
                hint: 'forms.taxRules.originFilledHint'.tr(),
                controller: _entity,
                readOnly: true,
              ), size: small),
            // UF do destinatário — vazio = coringa interestadual. Sequência
            // de preenchimento (rodada 2026-09-01): estado → sentido → CFOP.
            field(SetesLookupField(
              label: 'forms.taxRules.state'.tr(),
              display: v.stateId == null ? '' : v.stateName,
              onSearch: _pickState,
              onClear: v.stateId == null
                  ? null
                  : () => _emit(v.copyWith(
                      stateId: () => null, stateName: '', cfopId: '')),
            ), size: medium),
            // Sentido da regra — OBRIGATÓRIO E/S, sem "Ambos" (decisão 35:
            // regra nunca vale para os dois sentidos; paridade NAT_SENTIDO).
            // Vem ANTES do CFOP: sentido + UF definem a alçada da lista.
            field(SetesDropdown<String>(
              label: 'forms.taxRules.direction'.tr(),
              value: v.direction,
              items: const ['S', 'E'],
              itemLabel: (code) => code == 'E'
                  ? 'forms.taxRules.directionIn'.tr()
                  : 'forms.taxRules.directionOut'.tr(),
              onChanged: (sel) {
                if (sel == null || sel == v.direction) return;
                // sentido mudou = alçada mudou — CFOP escolhido cai
                _emit(v.copyWith(direction: sel, cfopId: ''));
              },
            ), size: medium),
            // CFOP por ALÇADA: lista filtrada pelo 1º dígito (mesma UF do
            // emitente = 1/5; outra UF = 2/6; EX = 3/7; UF vazia = os 3).
            // O campo exibe só o código — um quarto.
            field(SetesLookupField(
              label: 'forms.taxRules.cfop'.tr(),
              display: v.cfopId,
              onSearch: _pickCfop,
              onClear: v.cfopId.isEmpty
                  ? null
                  : () => _emit(v.copyWith(cfopId: '')),
            ), size: small),
            field(SetesRadioGroup<String>(
              label: 'forms.taxRules.finalConsumer'.tr(),
              value: v.finalConsumer,
              options: _yesNo,
              onChanged: (sel) =>
                  _emit(v.copyWith(finalConsumer: sel ?? 'N')),
            ), size: full),
            field(SetesRadioGroup<String>(
              label: 'forms.taxRules.simples'.tr(),
              value: v.simples,
              options: _yesNo,
              onChanged: (sel) => _emit(v.copyWith(simples: sel ?? 'N')),
            ), size: full),
            field(SetesRadioGroup<String>(
              label: 'forms.taxRules.st'.tr(),
              value: v.st,
              options: _yesNo,
              onChanged: (sel) => _emit(v.copyWith(st: sel ?? 'N')),
            ), size: full),
          ]),
        ],
      ),
    );
  }
}

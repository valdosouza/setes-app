import 'package:core/core.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:setes_validators/setes_validators.dart';
import 'package:setes_widgets/setes_widgets.dart';

import '../../../../shared/feedback/feedback.dart';
import '../../../../shared/feedback/form_pendency.dart';
import '../../../../shared/register/register_form_shell.dart';
import '../../../../shared/session/current_interface.dart';
import '../../data/datasource/merchandise_lookup_datasource.dart';
import '../../domain/decimal_pt_br.dart';
import '../../domain/entity/merchandise_entity.dart';
import '../../domain/entity/trade_unit_entity.dart';
import '../../domain/trade_unit_preview.dart';
import '../bloc/trade_units_bloc.dart';
import '../widget/catalog_item_dialog.dart';
import '../widget/gtin_taken.dart';

/// Teto do fator — `decimalField({ scale: 6, max: 99999999.999999 })`
/// do DTO da API (`merchandise.dto.ts:48`).
const double tradeUnitFactorMax = 99999999.999999;
const int tradeUnitFactorScale = 6;

/// Sub-rota "Unidades e GTIN" do produto (vinculada B —
/// prompt_modulo_products.md §12.1; PROD.E2.P3): cabeçalho só leitura,
/// grade de níveis (o 1 é a base: selo, fator 1 fixo, não sai), as duas
/// designações (D-PR16 — só de nível GRAVADO, decisão do Valdo de
/// 2026-11-20) e a prévia fiscal só leitura com avisos sem bloquear
/// (RF-NFE-10/11). GTIN conferido ao digitar pelo espelho Dart
/// `SetesValidators.isGtin` (o MESMO vetor da API). Gravação: a grade
/// inteira + as designações num PUT (A-PR2 — designação intocada vai
/// AUSENTE). A volta é para a ficha (`/home/merchandise/?id=N`).
class TradeUnitsPage extends StatefulWidget {
  const TradeUnitsPage({required this.merchandiseId, this.navigate, super.key});

  final int merchandiseId;

  /// Navegação da volta (padrão `Modular.to.navigate`) — o teste observa.
  final void Function(String route)? navigate;

  @override
  State<TradeUnitsPage> createState() => _TradeUnitsPageState();
}

/// Linha da grade em edição ([level] null = nível novo, ainda sem número).
class _Row {
  _Row({
    this.level,
    this.measureId,
    this.abbreviation = '',
    this.measureDisplay = '',
    this.packageId,
    this.packageDisplay = '',
    String factor = '',
    String gtin = '',
  })  : factor = TextEditingController(text: factor),
        gtin = TextEditingController(text: gtin);

  factory _Row.from(MerchandiseTradeUnit u) => _Row(
        level: u.level,
        measureId: u.measureId,
        abbreviation: u.measureAbbreviation ?? '',
        measureDisplay: MerchandiseLookup(
                id: u.measureId,
                abbreviation: u.measureAbbreviation,
                description: u.measureDescription)
            .displayWithAbbreviation,
        packageId: u.packageId,
        packageDisplay: u.packageDescription ?? '',
        factor: formatDecimalPtBr(u.factor),
        gtin: u.gtin ?? '',
      );

  final int? level;
  int? measureId;
  String abbreviation;
  String measureDisplay;
  int? packageId;
  String packageDisplay;
  final TextEditingController factor;
  final TextEditingController gtin;
  final factorFocus = FocusNode();
  final gtinFocus = FocusNode();
  final factorKey = GlobalKey<FormFieldState<String>>();
  final gtinKey = GlobalKey<FormFieldState<String>>();

  bool get isBase => level == 1;

  void dispose() {
    factor.dispose();
    gtin.dispose();
    factorFocus.dispose();
    gtinFocus.dispose();
  }
}

class _TradeUnitsPageState extends State<TradeUnitsPage> {
  late final TradeUnitsBloc _bloc;
  late final MerchandiseLookupDatasource _lookup;

  List<_Row> _rows = [];
  int? _taxable;
  int? _defaultSale;
  MerchandiseTradeUnits _saved = const MerchandiseTradeUnits();
  int _version = -1;
  final _taxableFocus = FocusNode();
  final _defaultSaleFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _bloc = Modular.get<TradeUnitsBloc>()
      ..add(TradeUnitsRequested(widget.merchandiseId));
    _lookup = Modular.get<MerchandiseLookupDatasource>();
  }

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    _taxableFocus.dispose();
    _defaultSaleFocus.dispose();
    _bloc.close();
    super.dispose();
  }

  void _back() => (widget.navigate ?? Modular.to.navigate)(
      '/home/merchandise/?id=${widget.merchandiseId}');

  /// Remonta as linhas a cada leitura da API (a falha de gravação não muda
  /// a [TradeUnitsReady.version] — o digitado fica).
  void _adopt(TradeUnitsReady state) {
    if (state.version == _version) return;
    _version = state.version;
    for (final r in _rows) {
      r.dispose();
    }
    _saved = state.units;
    _rows = [for (final u in state.units.levels) _Row.from(u)];
    _taxable = state.units.taxableTradeLevel;
    _defaultSale = state.units.defaultSaleTradeLevel;
  }

  // ------------------------------------------------------------------
  // Listas de apoio — medida e embalagem com "criar na hora" pelo diálogo
  // de 2 campos (D-PR28; o mesmo da ficha do PROD.E2.P2).
  // ------------------------------------------------------------------

  Future<MerchandiseLookup?> _guardCreate(
      Future<MerchandiseLookup> Function() create) async {
    try {
      return await create();
    } on Failure catch (failure) {
      if (mounted) await showFailureFeedback(context, failure);
    } catch (err) {
      if (mounted) {
        await showFailureFeedback(context, Failure(message: err.toString()));
      }
    }
    return null;
  }

  Future<MerchandiseLookup?> _pick(
    String title,
    Future<List<MerchandiseLookup>> Function(String) search,
    String Function(MerchandiseLookup) label,
    Future<MerchandiseLookup?> Function(String)? onCreate,
  ) =>
      showSetesLookup<MerchandiseLookup>(
        context: context,
        title: title,
        filterHint: 'register.filterHint'.tr(),
        emptyText: 'register.emptyList'.tr(),
        onSearch: search,
        itemId: (i) => i.id,
        itemLabel: label,
        onCreate: onCreate,
        createLabel: onCreate == null
            ? null
            : (f) => 'forms.merchandise.createItem'.tr(args: [f]),
      );

  /// PROD.E2.P7 (D-PR33): criar na hora só com o CATALOGAR na interface
  /// `merchandise`; sem ele a lista de apoio só pesquisa. Lido a cada abertura.
  bool get _canCatalog => CurrentInterface.can('CATALOGAR');

  Future<void> _pickMeasure(_Row row) async {
    final picked = await _pick(
      'forms.merchandise.measureLookupTitle'.tr(),
      _lookup.measures,
      (i) => i.displayWithAbbreviation,
      !_canCatalog ? null : (filter) async {
        final draft = await showCatalogItemDialog(
          context,
          title: 'forms.merchandise.newMeasure'.tr(),
          description: filter,
          abbreviationMax: 5,
          abbreviationRequired: true,
          abbreviationHint: 'forms.merchandise.measureAbbreviationHint'.tr(),
        );
        if (draft == null) return null;
        return _guardCreate(() =>
            _lookup.createMeasure(draft.description, draft.abbreviation!));
      },
    );
    if (picked != null) {
      setState(() {
        row.measureId = picked.id;
        row.abbreviation = picked.abbreviation ?? '';
        row.measureDisplay = picked.displayWithAbbreviation;
      });
    }
  }

  Future<void> _pickPackage(_Row row) async {
    final picked = await _pick(
      'forms.merchandise.packageLookupTitle'.tr(),
      _lookup.packages,
      (i) => i.display,
      !_canCatalog ? null : (filter) async {
        final draft = await showCatalogItemDialog(
          context,
          title: 'forms.merchandise.newPackage'.tr(),
          description: filter,
          abbreviationMax: 3,
          abbreviationRequired: false,
          abbreviationHint: 'forms.merchandise.packageAbbreviationHint'.tr(),
        );
        if (draft == null) return null;
        return _guardCreate(() =>
            _lookup.createPackage(draft.description, draft.abbreviation));
      },
    );
    if (picked != null) {
      setState(() {
        row.packageId = picked.id;
        row.packageDisplay = picked.display;
      });
    }
  }

  // ------------------------------------------------------------------
  // Grade: acrescentar e remover (D-PR30 — nível designado não sai).
  // ------------------------------------------------------------------

  void _addRow() => setState(() => _rows.add(_Row()));

  Future<void> _removeRow(_Row row) async {
    final designation = row.level == null
        ? null
        : row.level == _taxable
            ? 'forms.merchandise.tradeUnits.designatedTaxable'
            : row.level == _defaultSale
                ? 'forms.merchandise.tradeUnits.designatedDefaultSale'
                : null;
    if (designation != null) {
      await showValidationFeedback(
          context,
          'forms.merchandise.tradeUnits.designatedRemove'
              .tr(args: [designation.tr()]));
      return;
    }
    setState(() {
      _rows.remove(row);
      row.dispose();
    });
  }

  // ------------------------------------------------------------------
  // Validação local (R3) — espelho do DTO da API e de D-PR19/D-PR31.
  // ------------------------------------------------------------------

  String? _factorError(_Row row) {
    if (row.isBase) return null;
    final text = row.factor.text.trim();
    if (text.isEmpty) {
      return 'register.requiredField'
          .tr(args: ['forms.merchandise.tradeUnits.factor'.tr()]);
    }
    final value = parseDecimalPtBr(text);
    if (value == null || value <= 0) {
      return 'forms.merchandise.tradeUnits.factorInvalid'.tr();
    }
    if (decimalPlacesPtBr(text) > tradeUnitFactorScale) {
      return 'forms.merchandise.tradeUnits.factorPlaces'.tr();
    }
    if (value > tradeUnitFactorMax) {
      return 'forms.merchandise.tradeUnits.factorMax'.tr();
    }
    return null;
  }

  String? _gtinError(_Row row) {
    final text = row.gtin.text.trim();
    if (text.isEmpty) return null;
    return SetesValidators.isGtin(text)
        ? null
        : 'forms.merchandise.gtinInvalid'.tr();
  }

  double _factorOf(_Row row) =>
      row.isBase ? 1 : (parseDecimalPtBr(row.factor.text) ?? 0);

  /// Repetidos na grade (só a partir da 2ª ocorrência — a linha marcada é
  /// a repetida, como a API faz).
  String? _gtinRepeated(int index) {
    final text = _rows[index].gtin.text.trim();
    if (text.isEmpty || !SetesValidators.isGtin(text)) return null;
    final id = SetesValidators.gtinIdentity(text);
    for (var i = 0; i < index; i++) {
      final other = _rows[i].gtin.text.trim();
      if (other.isNotEmpty && SetesValidators.gtinIdentity(other) == id) {
        return 'forms.merchandise.tradeUnits.gtinRepeated'.tr();
      }
    }
    return null;
  }

  String? _unitFactorRepeated(int index) {
    final row = _rows[index];
    if (row.measureId == null) return null;
    for (var i = 0; i < index; i++) {
      if (_rows[i].measureId == row.measureId &&
          _factorOf(_rows[i]) == _factorOf(row)) {
        return 'forms.merchandise.tradeUnits.unitFactorRepeated'.tr();
      }
    }
    return null;
  }

  /// Campos NA ORDEM da tela; names = caminhos do `fields[]` da API.
  List<PendencyField> get _pendencyFields => [
        for (var i = 0; i < _rows.length; i++) ...[
          PendencyField(
            name: 'levels.$i.measureId',
            validate: () => _rows[i].measureId == null
                ? 'register.requiredField'
                    .tr(args: ['forms.merchandise.tradeUnits.unit'.tr()])
                : null,
          ),
          PendencyField(name: 'levels.$i.packageId', validate: () => null),
          PendencyField(
            name: 'levels.$i.factor',
            focusNode: _rows[i].factorFocus,
            fieldKey: _rows[i].factorKey,
            validate: () => _factorError(_rows[i]) ?? _unitFactorRepeated(i),
          ),
          PendencyField(
            name: 'levels.$i.gtin',
            focusNode: _rows[i].gtinFocus,
            fieldKey: _rows[i].gtinKey,
            validate: () => _gtinError(_rows[i]) ?? _gtinRepeated(i),
          ),
          PendencyField(name: 'levels.$i.level', validate: () => null),
        ],
        PendencyField(
            name: 'defaultSaleTradeLevel',
            focusNode: _defaultSaleFocus,
            validate: () => null),
        PendencyField(
            name: 'taxableTradeLevel',
            focusNode: _taxableFocus,
            validate: () => null),
        PendencyField(name: 'levels', validate: () => null),
      ];

  TradeLevelDesignation _designation(int? current, int? saved) =>
      current == saved
          ? const TradeLevelDesignation.keep()
          : TradeLevelDesignation.set(current);

  Future<void> _save() async {
    if (!await ensureNoPendency(context, _pendencyFields)) return;
    _bloc.add(TradeUnitsSaveRequested(MerchandiseTradeUnitsInput(
      levels: [
        for (final r in _rows)
          MerchandiseTradeUnitInput(
            level: r.level,
            measureId: r.measureId!,
            packageId: r.packageId,
            factor: _factorOf(r),
            gtin: r.gtin.text,
          ),
      ],
      taxable: _designation(_taxable, _saved.taxableTradeLevel),
      defaultSale: _designation(_defaultSale, _saved.defaultSaleTradeLevel),
    )));
  }

  // ------------------------------------------------------------------
  // Tela
  // ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<TradeUnitsBloc, TradeUnitsState>(
        bloc: _bloc,
        listenWhen: (_, s) =>
            s is TradeUnitsActionFailure ||
            s is TradeUnitsActionSuccess ||
            s is TradeUnitsLoadFailed,
        listener: (context, state) async {
          switch (state) {
            case TradeUnitsActionSuccess():
              showSuccessFeedback(context, 'register.saved');
            case TradeUnitsActionFailure(:final failure):
              await showServerFieldFeedback(
                  context, gtinTakenFailure(failure), _pendencyFields);
            case TradeUnitsLoadFailed(:final failure):
              await showFailureFeedback(context, failure);
              if (mounted) _back();
            default:
          }
        },
        buildWhen: (_, s) => s is TradeUnitsReady || s is TradeUnitsLoading,
        builder: (context, state) {
          if (state is! TradeUnitsReady) {
            return RegisterFormShell(
              title: 'forms.merchandise.tradeUnits.title'.tr(),
              onBack: _back,
              creating: false,
              child: const SetesCircularProgressIndicator(),
            );
          }
          _adopt(state);
          return RegisterFormShell(
            title: 'forms.merchandise.tradeUnits.title'.tr(),
            onBack: _back,
            creating: false,
            saving: state.saving,
            onSave: _save,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SetesText(
                  'forms.merchandise.tradeUnits.header'.tr(args: [
                    state.header.identifier,
                    state.header.description,
                  ]),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                for (final row in _rows) _rowCard(row),
                Align(
                  alignment: Alignment.centerLeft,
                  child: SetesButton(
                    kind: SetesButtonKind.text,
                    onPressed: _addRow,
                    icon: Icons.add,
                    label: 'forms.merchandise.tradeUnits.addLevel'.tr(),
                  ),
                ),
                const SizedBox(height: 16),
                SetesText('forms.merchandise.tradeUnits.designations'.tr(),
                    style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 8),
                _designationField(
                  key: const ValueKey('defaultSaleTradeLevel'),
                  label: 'forms.merchandise.tradeUnits.defaultSale'.tr(),
                  emptyLabel:
                      'forms.merchandise.tradeUnits.defaultSaleEmpty'.tr(),
                  value: _defaultSale,
                  focusNode: _defaultSaleFocus,
                  onChanged: (v) => setState(() => _defaultSale = v),
                ),
                const SizedBox(height: 8),
                _designationField(
                  key: const ValueKey('taxableTradeLevel'),
                  label: 'forms.merchandise.tradeUnits.taxable'.tr(),
                  emptyLabel: 'forms.merchandise.tradeUnits.taxableEmpty'.tr(),
                  value: _taxable,
                  focusNode: _taxableFocus,
                  onChanged: (v) => setState(() => _taxable = v),
                ),
                const SizedBox(height: 16),
                _preview(),
              ],
            ),
          );
        },
      );

  Widget _rowCard(_Row row) {
    final title = row.level == null
        ? 'forms.merchandise.tradeUnits.newLevel'.tr()
        : 'forms.merchandise.tradeUnits.level'.tr(args: ['${row.level}']);
    return SetesCard(
      key: ObjectKey(row),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            SetesText(title, style: Theme.of(context).textTheme.titleSmall),
            if (row.isBase) ...[
              const SizedBox(width: 8),
              SetesChip(label: 'forms.merchandise.tradeUnits.base'.tr()),
            ],
            const Spacer(),
            if (!row.isBase)
              SetesIconButton(
                tooltip: 'forms.merchandise.tradeUnits.removeLevel'.tr(),
                icon: Icons.delete_outline,
                onPressed: () => _removeRow(row),
              ),
          ]),
          Wrap(spacing: 12, runSpacing: 8, children: [
            SizedBox(
              width: 260,
              child: SetesLookupField(
                label: 'forms.merchandise.tradeUnits.unit'.tr(),
                display: row.measureDisplay,
                onSearch: () => _pickMeasure(row),
              ),
            ),
            SizedBox(
              width: 220,
              child: SetesLookupField(
                label: 'forms.merchandise.tradeUnits.package'.tr(),
                display: row.packageDisplay,
                onSearch: () => _pickPackage(row),
                onClear: () => setState(() {
                  row.packageId = null;
                  row.packageDisplay = '';
                }),
              ),
            ),
            SizedBox(
              width: 180,
              child: SetesTextField(
                label: 'forms.merchandise.tradeUnits.factor'.tr(),
                controller: row.factor,
                readOnly: row.isBase,
                focusNode: row.factorFocus,
                fieldKey: row.factorKey,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                validator: (_) => _factorError(row),
                onChanged: (_) => setState(() {}),
              ),
            ),
            SizedBox(
              width: 220,
              child: SetesTextField(
                label: 'forms.merchandise.tradeUnits.gtin'.tr(),
                controller: row.gtin,
                focusNode: row.gtinFocus,
                fieldKey: row.gtinKey,
                keyboardType: TextInputType.number,
                validator: (_) => _gtinError(row),
                onChanged: (_) {
                  // ao digitar (§12.1): a forma + DV aparecem já
                  row.gtinKey.currentState?.validate();
                  setState(() {});
                },
              ),
            ),
          ]),
          if (row.level == null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: SetesText(
                'forms.merchandise.tradeUnits.saveToDesignate'.tr(),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }

  /// Só níveis GRAVADOS (com número) entram na lista (decisão 2).
  Widget _designationField({
    required Key key,
    required String label,
    required String emptyLabel,
    required int? value,
    required FocusNode focusNode,
    required ValueChanged<int?> onChanged,
  }) {
    final saved = [for (final r in _rows) if (r.level != null) r];
    final current = saved.any((r) => r.level == value) ? value : null;
    return KeyedSubtree(
      key: key,
      child: SetesDropdown<int?>(
      // remonta a cada leitura da API (a designação gravada pode mudar)
      key: ValueKey(_version),
      focusNode: focusNode,
      value: current,
      label: label,
      items: [
        null,
        for (final r in saved) r.level,
      ],
      itemLabel: (level) {
        if (level == null) return emptyLabel;
        final r = saved.firstWhere((r) => r.level == level);
        return 'forms.merchandise.tradeUnits.levelOption'.tr(args: [
          '${r.level}',
          r.abbreviation,
          r.isBase ? '1' : r.factor.text,
        ]);
      },
      onChanged: onChanged,
      outlined: false,
      isExpanded: false,
      ),
    );
  }

  Widget _preview() {
    final levels = [
      for (final r in _rows)
        TradeUnitPreviewLevel(
          level: r.level,
          abbreviation: r.abbreviation,
          factor: r.isBase ? 1 : parseDecimalPtBr(r.factor.text),
          gtin: SetesValidators.isGtin(r.gtin.text.trim()) ? r.gtin.text : null,
        ),
    ];
    final lines = tradeUnitPreview(levels, _taxable);
    final small = Theme.of(context).textTheme.bodySmall;
    return Column(
      key: const ValueKey('tradeUnitsPreview'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SetesText('forms.merchandise.tradeUnits.preview'.tr(),
            style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 4),
        for (final l in lines) ...[
          SetesText('forms.merchandise.tradeUnits.previewSold'
              .tr(args: [l.uCom])),
          SetesText(
            'forms.merchandise.tradeUnits.previewLine'.tr(args: [
              l.uCom,
              l.cEan,
              l.uTrib,
              l.cEanTrib,
              l.qTribPerUnit == null ? '—' : formatDecimalPtBr(l.qTribPerUnit!),
            ]),
            style: small,
          ),
          if (l.gtinPairMismatch)
            SetesText('forms.merchandise.tradeUnits.warnGtinPair'.tr(),
                style: small?.copyWith(
                    color: Theme.of(context).colorScheme.error)),
          if (l.taxableNotSmallestGtin)
            SetesText('forms.merchandise.tradeUnits.warnNotSmallest'.tr(),
                style: small?.copyWith(
                    color: Theme.of(context).colorScheme.error)),
          const SizedBox(height: 6),
        ],
      ],
    );
  }
}

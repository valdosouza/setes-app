import 'package:core/core.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:setes_validators/setes_validators.dart';
import 'package:setes_widgets/setes_widgets.dart';

import '../../../../shared/feedback/feedback.dart';
import '../../../../shared/feedback/form_pendency.dart';
import '../../../../shared/field_config/entity/field_config_entity.dart';
import '../../../../shared/field_config/field_config_loader.dart';
import '../../../../shared/field_config/field_config_of.dart';
import '../../../../shared/linked/linked_card.dart';
import '../../../../shared/linked/linked_panel.dart';
import '../../../../shared/linked/open_linked_interface.dart';
import '../../../../shared/register/register_form_shell.dart';
import '../../../../shared/register/register_search_page.dart';
import '../../../../shared/search/search_criteria_datasource.dart';
import '../../../../shared/search/search_criterion.dart';
import '../../../../shared/session/current_interface.dart';
import '../../data/datasource/merchandise_lookup_datasource.dart';
import '../../domain/decimal_pt_br.dart';
import '../../domain/entity/merchandise_entity.dart';
import '../bloc/merchandise_bloc.dart';
import '../widget/catalog_item_dialog.dart';
import '../widget/gtin_taken.dart';

/// Tela de Produtos — interface 'merchandise' (prompt_modulo_products.md
/// §10.1/§16.4, D-PR3; PROD.E2.P2). Lista paginada com Pesquisa Avançada
/// (critérios servidos por GET /api/merchandise/search-criteria). Ficha em
/// TRÊS abas no molde do services (decisão do Valdo, 2026-11-20):
/// Principal (código, descrição, tipo P/M, categoria, marca criada na hora,
/// plano financeiro, unidade-base — unidade e embalagem criadas na hora,
/// GTIN —, ativo, observação), Fiscal (NCM, CEST, origem, finalidade e o
/// selo "Passível de ST (CEST informado)" — RF-NFE-07/08/09) e Preços
/// (grade por tabela viva com a comissão — D-PR9).
///
/// Feedback 100% via PONTE (Framework de Mensagens): pendência uma por vez
/// trocando para a aba do campo (R3); fields[] do servidor ancorado pelo
/// caminho do payload (`ncm`, `baseUnit.gtin`, `prices.0.aliqKickback`).
/// Catálogo de campos da interface pelo FieldConfigLoader (caption,
/// obrigatório e máscara do cliente, pelos nomes das colunas).
///
/// Painel de vínculos abaixo das abas (D-PR25 §10.1/§10.5; PROD.E2.P4): só
/// no produto já salvo, com as contagens do GET /:id/links; os cartões
/// desligam enquanto houver edição pendente.
class MerchandisePage extends StatefulWidget {
  const MerchandisePage(
      {required this.title, this.initialId, this.navigate, super.key});

  /// Nome da interface no menu (trCatalog) — título das duas telas.
  final String title;

  /// Deep link `?id=N` (PROD.E2.P3): abre direto a ficha desse produto —
  /// a volta da sub-rota "Unidades e GTIN" e o F5 da ficha.
  final int? initialId;

  /// Navegador dos cartões do painel de vínculos; null = o do Modular (o
  /// teste injeta um falso).
  final LinkedNavigate? navigate;

  @override
  State<MerchandisePage> createState() => _MerchandisePageState();
}

class _MerchandisePageState extends State<MerchandisePage>
    with FieldConfigLoader {
  late final MerchandiseBloc _bloc;
  late final MerchandiseLookupDatasource _lookup;
  late final SearchCriteriaDatasource _searchDatasource;

  /// Critérios da pesquisa avançada (D-BA2). Falha = lista sem o botão.
  List<SearchCriterion> _searchCriteria = const [];

  final _formViewKey = GlobalKey<_MerchandiseFormViewState>();

  @override
  void initState() {
    super.initState();
    // Com deep link, SÓ a ficha (o bloc trata tipos de evento em paralelo:
    // a lista pedida junto poderia chegar depois e cobrir a ficha); a volta
    // à lista recarrega pelo MerchandiseBackToListPressed.
    final initialId = widget.initialId;
    _bloc = Modular.get<MerchandiseBloc>()
      ..add(initialId == null
          ? const MerchandiseListRequested('')
          : MerchandiseEditPressed(initialId));
    _lookup = Modular.get<MerchandiseLookupDatasource>();
    _searchDatasource = Modular.get<SearchCriteriaDatasource>();
    _loadSearchCriteria();
    loadFieldConfig('merchandise'); // engine de campos configuráveis
  }

  Future<void> _loadSearchCriteria() async {
    try {
      final criteria = await _searchDatasource.criteria();
      if (mounted) setState(() => _searchCriteria = criteria);
    } catch (_) {
      // sem critérios = sem botão; o filtro rápido segue funcionando
    }
  }

  Widget _buildSearch(MerchandiseListState state) =>
      RegisterSearchPage<MerchandiseListItem>(
        title: 'register.listTitle'.tr(args: [widget.title]),
        configModuleKey: 'merchandise',
        items: state.items,
        loading: state.loading,
        avatarBuilder: (m) => '${m.id}',
        rowBuilder: (m) => [
          m.description,
          'forms.merchandise.identifierRow'.tr(args: [
            m.identifier,
            m.categoryDescription ?? '',
          ]),
          m.active == 'S'
              ? 'forms.merchandise.activeRow'.tr()
              : 'forms.merchandise.inactiveRow'.tr(),
        ],
        page: state.request.page,
        pageSize: state.request.pageSize,
        total: state.total,
        onPageChanged: (page) =>
            _bloc.add(MerchandiseListRequested(state.request.filter, page: page)),
        onPageSizeChanged: (size) =>
            _bloc.add(MerchandiseListRequested(state.request.filter, pageSize: size)),
        filter: state.request.filter,
        onFilterChanged: (filter) =>
            _bloc.add(MerchandiseListRequested(filter)),
        searchCriteria: _searchCriteria,
        searchDatasource: _searchDatasource,
        criteriaValues: state.request.criteria,
        onCriteriaChanged: (criteria) => _bloc
            .add(MerchandiseListRequested(state.request.filter, criteria: criteria)),
        // Ordenação (PAG.E2): a API diz os campos; o bloc aplica e grava.
        sort: state.request.sort,
        sortOptions: state.sortOptions,
        onSortChanged: (sort) => _bloc.add(MerchandiseSortRequested(sort)),
        onNew: () => _bloc.add(const MerchandiseNewPressed()),
        onView: (m) => _bloc.add(MerchandiseEditPressed(m.id)),
      );

  Widget _buildForm(MerchandiseFormState state) => _MerchandiseFormView(
        key: _formViewKey,
        title: widget.title,
        state: state,
        datasource: _lookup,
        fieldConfig: fieldConfig,
        onSave: (event) => _bloc.add(event),
        onBack: () => _bloc.add(const MerchandiseBackToListPressed()),
        navigate: widget.navigate,
        onDelete: state.editing == null
            ? null
            : () => _bloc.add(MerchandiseDeleteRequested(state.editing!.id)),
      );

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<MerchandiseBloc, MerchandiseState>(
        bloc: _bloc,
        listenWhen: (_, current) =>
            current is MerchandiseActionSuccess ||
            current is MerchandiseActionFailure,
        listener: (context, state) {
          if (state is MerchandiseActionSuccess) {
            showSuccessFeedback(context, state.messageKey);
            return;
          }
          final failure = (state as MerchandiseActionFailure).failure;
          final form = _formViewKey.currentState;
          if (failure.fields.isNotEmpty && form != null) {
            form.showServerFieldError(failure);
          } else {
            showFailureFeedback(context, failure);
          }
        },
        buildWhen: (_, current) =>
            current is MerchandiseListState || current is MerchandiseFormState,
        builder: (context, state) => switch (state) {
          MerchandiseFormState() => _buildForm(state),
          MerchandiseListState() => _buildSearch(state),
          _ => _buildSearch(const MerchandiseListState(loading: true)),
        },
      );
}


void _modularNavigate(String url, Object? title) =>
    Modular.to.navigate(url, arguments: title);

/// double → texto pt-BR com 2 casas ('' para null).
String _formatDecimal(double? value) =>
    value == null ? '' : value.toStringAsFixed(2).replaceAll('.', ',');

/// Domínios fixos da aba Fiscal — os MESMOS da API (`TAX_RULE_ORIGINS`,
/// `TAX_RULE_PURPOSES`); rótulos únicos em `forms.taxRules.*` (RF-NFE-09
/// para a origem; a finalidade é presunção do cadastro, sem regra com ID).
const merchandiseOrigins = ['0', '1', '2', '3', '4', '5', '6', '7', '8'];
const merchandisePurposes = ['0', '1', '2', '3', '4', '5', '6', '7'];

/// Item de lista fixa (origem/finalidade) na lista de apoio.
class _CodeOption {
  const _CodeOption(this.code, this.label);
  final String code;
  final String label;
}


/// Ficha do produto (RegisterFormShell + TabBar): Principal × Fiscal × Preços.
class _MerchandiseFormView extends StatefulWidget {
  const _MerchandiseFormView({
    required this.title,
    required this.state,
    required this.datasource,
    required this.fieldConfig,
    required this.onSave,
    required this.onBack,
    required this.onDelete,
    this.navigate,
    super.key,
  });

  final String title;
  final MerchandiseFormState state;
  final MerchandiseLookupDatasource datasource;
  final List<FieldConfigEntity> fieldConfig;
  final void Function(MerchandiseSaveRequested event) onSave;
  final VoidCallback onBack;
  final VoidCallback? onDelete;
  final LinkedNavigate? navigate;

  @override
  State<_MerchandiseFormView> createState() => _MerchandiseFormViewState();
}

class _MerchandiseFormViewState extends State<_MerchandiseFormView>
    with SingleTickerProviderStateMixin {
  static const _tabMain = 0;
  static const _tabFiscal = 1;
  static const _tabPrices = 2;

  late final TabController _tabs = TabController(length: 3, vsync: this);

  late final TextEditingController _identifier;
  late final TextEditingController _description;
  late final TextEditingController _gtin;
  late final TextEditingController _note;
  late final TextEditingController _ncm;
  late final TextEditingController _cest;

  /// Grade: uma linha por tabela viva; valor e comissão nos controllers.
  late final List<MerchandisePrice> _priceRows;
  final Map<int, TextEditingController> _priceControllers = {};
  final Map<int, TextEditingController> _commissionControllers = {};
  final Map<String, FocusNode> _gridFocus = {};
  final Map<String, GlobalKey<FormFieldState<String>>> _gridKeys = {};

  /// Nomes do PAYLOAD dos campos de texto (casam com o fields[] do Zod).
  static const _fieldNames = [
    'identifier', 'description', 'baseUnit.gtin', 'note', 'ncm', 'cest',
  ];
  final _focus = {for (final name in _fieldNames) name: FocusNode()};
  final _keys = {
    for (final name in _fieldNames) name: GlobalKey<FormFieldState<String>>(),
  };

  String _kind = 'P';
  String _active = 'S';
  int? _categoryId;
  String _categoryDisplay = '';
  int? _brandId;
  String _brandDisplay = '';
  int? _financialPlansId;
  String _financialPlansDisplay = '';
  int? _measureId;
  String _measureDisplay = '';
  int? _packageId;
  String _packageDisplay = '';
  String _origin = '0';
  String _purpose = '1';

  MerchandiseFull? get _editing => widget.state.editing;

  /// Retrato dos valores ao abrir o produto salvo (null = produto novo, sem
  /// painel) — a edição pendente é a diferença para ele (escolha 1 da ficha
  /// do PROD.E2.P4): voltar o valor ao original religa os cartões.
  List<Object?>? _original;

  /// Pendência desenhada por último — o ouvinte dos campos de texto só
  /// redesenha quando ela muda, não a cada tecla.
  bool _drawnPending = false;

  List<Object?> _values() => [
        for (final c in _textControllers) c.text,
        _kind, _active, _categoryId, _brandId, _financialPlansId,
        _measureId, _packageId, _origin, _purpose,
        for (final row in _priceRows) ...[
          _priceControllers[row.priceListId]!.text,
          _commissionControllers[row.priceListId]!.text,
        ],
      ];

  List<TextEditingController> get _textControllers => [
        _identifier, _description, _gtin, _note, _ncm, _cest,
        ..._priceControllers.values,
        ..._commissionControllers.values,
      ];

  bool get _pending {
    final original = _original;
    return original != null && !listEquals(_values(), original);
  }

  void _onTextEdited() {
    if (mounted && _pending != _drawnPending) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    final editing = _editing;
    final base = editing?.baseUnit;
    _identifier  = TextEditingController(text: editing?.identifier ?? '');
    _description = TextEditingController(text: editing?.description ?? '');
    _gtin        = TextEditingController(text: base?.gtin ?? '');
    _note        = TextEditingController(text: editing?.note ?? '');
    _ncm         = TextEditingController(text: editing?.ncm ?? '');
    _cest        = TextEditingController(text: editing?.cest ?? '')
      ..addListener(() => setState(() {})); // o selo segue o CEST digitado
    _kind   = editing?.kind ?? 'P';
    _active = editing?.active ?? 'S';
    if (editing != null) {
      _categoryId      = editing.categoryId == 0 ? null : editing.categoryId;
      _categoryDisplay = editing.categoryDescription ?? '';
      _brandId         = editing.brandId == 0 ? null : editing.brandId;
      _brandDisplay    = editing.brandDescription ?? '';
    }
    _financialPlansId      = editing?.financialPlansId;
    _financialPlansDisplay = editing?.financialPlansDescription ?? '';
    // Produto do legado (baseUnit null): unidade vazia — o salvar a pede.
    _measureId      = base?.measureId;
    _measureDisplay = base?.measureDisplay ?? '';
    _packageId      = base?.packageId;
    _packageDisplay = base?.packageDescription ?? '';
    _origin  = editing?.origin ?? '0';
    _purpose = editing?.purpose ?? '1';

    _priceRows = widget.state.prices;
    for (var i = 0; i < _priceRows.length; i++) {
      final row = _priceRows[i];
      _priceControllers[row.priceListId] =
          TextEditingController(text: _formatDecimal(row.priceTag));
      _commissionControllers[row.priceListId] =
          TextEditingController(text: _formatDecimal(row.aliqKickback));
      for (final path in ['prices.$i.priceTag', 'prices.$i.aliqKickback']) {
        _gridFocus[path] = FocusNode();
        _gridKeys[path] = GlobalKey<FormFieldState<String>>();
      }
    }
    if (editing != null) {
      _original = _values();
      for (final c in _textControllers) {
        c.addListener(_onTextEdited);
      }
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    for (final c in [_identifier, _description, _gtin, _note, _ncm, _cest]) {
      c.dispose();
    }
    for (final node in [..._focus.values, ..._gridFocus.values]) {
      node.dispose();
    }
    for (final c in [
      ..._priceControllers.values,
      ..._commissionControllers.values,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  // ------------------------------------------------------------------
  // Listas de apoio (skill campo-lookup-fk.md) — "criar na hora" na marca
  // (direto) e na unidade/embalagem (diálogo de 2 campos — D-PR5/D-PR28).
  // ------------------------------------------------------------------

  Future<MerchandiseLookup?> _pick(
    String title,
    Future<List<MerchandiseLookup>> Function(String) search, {
    String Function(MerchandiseLookup item)? label,
    Future<MerchandiseLookup?> Function(String filter)? onCreate,
  }) =>
      showSetesLookup<MerchandiseLookup>(
        context: context,
        title: title,
        filterHint: 'register.filterHint'.tr(),
        emptyText: 'register.emptyList'.tr(),
        onSearch: search,
        itemId: (i) => i.id,
        itemLabel: label ?? (i) => i.display,
        onCreate: onCreate,
        createLabel: onCreate == null
            ? null
            : (f) => 'forms.merchandise.createItem'.tr(args: [f]),
      );

  /// Falha do "criar" (ex.: 403 PRIVILEGE_REQUIRED, 409 RESOURCE_BUSY) vai
  /// à ponte; a lista de apoio continua aberta.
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

  Future<MerchandiseLookup?> _createBrand(String filter) =>
      _guardCreate(() => widget.datasource.createBrand(filter));

  Future<MerchandiseLookup?> _createMeasure(String filter) async {
    final draft = await showCatalogItemDialog(
      context,
      title: 'forms.merchandise.newMeasure'.tr(),
      description: filter,
      abbreviationMax: 5,
      abbreviationRequired: true,
      abbreviationHint: 'forms.merchandise.measureAbbreviationHint'.tr(),
    );
    if (draft == null) return null;
    return _guardCreate(() => widget.datasource
        .createMeasure(draft.description, draft.abbreviation!));
  }

  Future<MerchandiseLookup?> _createPackage(String filter) async {
    final draft = await showCatalogItemDialog(
      context,
      title: 'forms.merchandise.newPackage'.tr(),
      description: filter,
      abbreviationMax: 3,
      abbreviationRequired: false,
      abbreviationHint: 'forms.merchandise.packageAbbreviationHint'.tr(),
    );
    if (draft == null) return null;
    return _guardCreate(() => widget.datasource
        .createPackage(draft.description, draft.abbreviation));
  }

  Future<void> _pickCategory() async {
    final picked =
        await _pick('lookup.categories'.tr(), widget.datasource.categories);
    if (picked != null) {
      setState(() {
        _categoryId = picked.id;
        _categoryDisplay = picked.display;
      });
    }
  }

  /// PROD.E2.P7 (D-PR33): criar na hora só com o CATALOGAR na interface
  /// `merchandise`; sem ele a lista de apoio só pesquisa. Lido a cada abertura.
  bool get _canCatalog => CurrentInterface.can('CATALOGAR');

  Future<void> _pickBrand() async {
    final picked = await _pick('forms.merchandise.brandLookupTitle'.tr(),
        widget.datasource.brands,
        onCreate: _canCatalog ? _createBrand : null);
    if (picked != null) {
      setState(() {
        _brandId = picked.id;
        _brandDisplay = picked.display;
      });
    }
  }

  Future<void> _pickFinancialPlan() async {
    final picked = await _pick(
        'lookup.financialPlans'.tr(), widget.datasource.financialPlans);
    if (picked != null) {
      setState(() {
        _financialPlansId = picked.id;
        _financialPlansDisplay = picked.display;
      });
    }
  }

  Future<void> _pickMeasure() async {
    final picked = await _pick('forms.merchandise.measureLookupTitle'.tr(),
        widget.datasource.measures,
        label: (i) => i.displayWithAbbreviation,
        onCreate: _canCatalog ? _createMeasure : null);
    if (picked != null) {
      setState(() {
        _measureId = picked.id;
        _measureDisplay = picked.displayWithAbbreviation;
      });
    }
  }

  Future<void> _pickPackage() async {
    final picked = await _pick('forms.merchandise.packageLookupTitle'.tr(),
        widget.datasource.packages,
        onCreate: _canCatalog ? _createPackage : null);
    if (picked != null) {
      setState(() {
        _packageId = picked.id;
        _packageDisplay = picked.display;
      });
    }
  }

  String _originLabel(String code) => 'forms.taxRules.origin$code'.tr();
  String _purposeLabel(String code) => 'forms.taxRules.purpose$code'.tr();

  Future<String?> _pickCode(
      String title, List<String> codes, String Function(String) label) async {
    final picked = await showSetesLookup<_CodeOption>(
      context: context,
      title: title,
      filterHint: 'register.filterHint'.tr(),
      emptyText: 'register.emptyList'.tr(),
      onSearch: (filter) async {
        final f = filter.trim().toLowerCase();
        return [
          for (final code in codes)
            if (f.isEmpty || label(code).toLowerCase().contains(f))
              _CodeOption(code, label(code)),
        ];
      },
      itemId: (o) => int.parse(o.code),
      itemAvatar: (o) => o.code,
      itemLabel: (o) => o.label,
    );
    return picked?.code;
  }

  Future<void> _pickOrigin() async {
    final code = await _pickCode('forms.merchandise.originLookupTitle'.tr(),
        merchandiseOrigins, _originLabel);
    if (code != null) setState(() => _origin = code);
  }

  Future<void> _pickPurpose() async {
    final code = await _pickCode('forms.merchandise.purposeLookupTitle'.tr(),
        merchandisePurposes, _purposeLabel);
    if (code != null) setState(() => _purpose = code);
  }

  // ------------------------------------------------------------------
  // Catálogo de campos (nomes das COLUNAS — seed 66 da interface).
  // ------------------------------------------------------------------

  FieldConfigEntity? _cfg(String field) =>
      fieldConfigOf(widget.fieldConfig, field);

  String _label(String field, String i18nKey) =>
      _cfg(field)?.caption ?? i18nKey.tr();

  bool _requiredCfg(String field) => _cfg(field)?.required ?? false;

  List<TextInputFormatter> _formatters(
      String field, List<TextInputFormatter> fallback) {
    final mask = _cfg(field)?.mask;
    return mask == null ? fallback : [SetesMaskFormatter(mask)];
  }

  String? _maskError(String field, String text) {
    final mask = _cfg(field)?.mask;
    if (mask == null || text.isEmpty) return null;
    return matchesMask(mask, text) ? null : 'forms.validation.mask'.tr();
  }

  String _unmasked(String field, TextEditingController controller) {
    final text = controller.text.trim();
    return _cfg(field)?.mask == null ? text : unmask(text);
  }

  String? _optionalUnmasked(String field, TextEditingController controller) {
    final text = _unmasked(field, controller);
    return text.isEmpty ? null : text;
  }

  String _requiredMessage(String field, String i18nKey) =>
      'register.requiredField'.tr(args: [_label(field, i18nKey)]);

  // ------------------------------------------------------------------
  // Validação (R3/R6): DTO Zod da API + catálogo do cliente.
  // ------------------------------------------------------------------

  String? _validateRequiredText(String field, String i18nKey, String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return _requiredMessage(field, i18nKey);
    return _maskError(field, text);
  }

  String? _validateOptionalText(String field, String i18nKey, String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) {
      return _requiredCfg(field) ? _requiredMessage(field, i18nKey) : null;
    }
    return _maskError(field, text);
  }

  /// Campo de forma fixa (NCM 8 — RF-NFE-07; CEST 7 — RF-NFE-08; GTIN):
  /// vazio só passa se o cliente não o tornou obrigatório.
  String? _validateShaped(String field, String i18nKey, String? value,
      bool Function(String) ok, String invalidKey) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) {
      return _requiredCfg(field) ? _requiredMessage(field, i18nKey) : null;
    }
    return ok(text) ? null : invalidKey.tr();
  }

  String? _validateNcm(String? v) => _validateShaped('ncm',
      'forms.merchandise.ncm', v, SetesValidators.isNcm,
      'forms.merchandise.ncmInvalid');

  String? _validateCest(String? v) => _validateShaped('cest',
      'forms.merchandise.cest', v, SetesValidators.isCest,
      'forms.merchandise.cestInvalid');

  String? _validateGtin(String? v) => _validateShaped('gtin',
      // forma + DV pelo espelho Dart da API (PROD.E2.P3.T1; RF-NFE-10)
      'forms.merchandise.gtin', v, SetesValidators.isGtin,
      'forms.merchandise.gtinInvalid');

  String? _validatePrice(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    final parsed = parseDecimalPtBr(text);
    return parsed == null || parsed < 0
        ? 'forms.merchandise.priceInvalid'.tr()
        : null;
  }

  String? _validateCommission(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    final parsed = parseDecimalPtBr(text);
    return parsed == null || parsed < 0 || parsed > 100
        ? 'forms.merchandise.commissionInvalid'.tr()
        : null;
  }

  void _toMain() => _tabs.animateTo(_tabMain);
  void _toFiscal() => _tabs.animateTo(_tabFiscal);
  void _toPrices() => _tabs.animateTo(_tabPrices);

  PendencyField _choice(String name, VoidCallback tab, bool missing,
          String field, String i18nKey) =>
      PendencyField(
        name: name,
        beforeFocus: tab,
        validate: () => missing ? _requiredMessage(field, i18nKey) : null,
      );

  PendencyField _text(
          String name, VoidCallback beforeFocus, String? Function() validate) =>
      PendencyField(
        name: name,
        beforeFocus: beforeFocus,
        focusNode: _focus[name],
        fieldKey: _keys[name],
        validate: validate,
      );

  PendencyField _grid(String path, String? Function() validate) =>
      PendencyField(
        name: path,
        beforeFocus: _toPrices,
        focusNode: _gridFocus[path],
        fieldKey: _gridKeys[path],
        validate: validate,
      );

  /// Campos NA ORDEM da tela (R3); names = caminhos do payload da API.
  List<PendencyField> get _pendencyFields => [
        _text('identifier', _toMain, () => _validateOptionalText(
            'identifier', 'forms.merchandise.identifier', _identifier.text)),
        _text('description', _toMain, () => _validateRequiredText(
            'description', 'forms.merchandise.description',
            _description.text)),
        PendencyField(name: 'kind', beforeFocus: _toMain, validate: () => null),
        _choice('categoryId', _toMain, _categoryId == null, 'tb_category_id',
            'forms.merchandise.category'),
        _choice('brandId', _toMain, _brandId == null, 'tb_brand_id',
            'forms.merchandise.brand'),
        _choice('financialPlansId', _toMain,
            _financialPlansId == null && _requiredCfg('tb_financial_plans_id'),
            'tb_financial_plans_id', 'forms.merchandise.financialPlan'),
        _choice('baseUnit.measureId', _toMain, _measureId == null,
            'tb_measure_id', 'forms.merchandise.measure'),
        _choice('baseUnit.packageId', _toMain,
            _packageId == null && _requiredCfg('tb_package_id'),
            'tb_package_id', 'forms.merchandise.package'),
        _text('baseUnit.gtin', _toMain, () => _validateGtin(_gtin.text)),
        PendencyField(
            name: 'baseUnit', beforeFocus: _toMain, validate: () => null),
        PendencyField(
            name: 'active', beforeFocus: _toMain, validate: () => null),
        _text('note', _toMain, () => _validateOptionalText(
            'note', 'forms.merchandise.note', _note.text)),
        _text('ncm', _toFiscal, () => _validateNcm(_ncm.text)),
        _text('cest', _toFiscal, () => _validateCest(_cest.text)),
        PendencyField(
            name: 'origin', beforeFocus: _toFiscal, validate: () => null),
        PendencyField(
            name: 'purpose', beforeFocus: _toFiscal, validate: () => null),
        for (var i = 0; i < _priceRows.length; i++) ...[
          _grid('prices.$i.priceTag', () => _validatePrice(
              _priceControllers[_priceRows[i].priceListId]!.text)),
          _grid('prices.$i.aliqKickback', () => _validateCommission(
              _commissionControllers[_priceRows[i].priceListId]!.text)),
        ],
        PendencyField(
            name: 'prices', beforeFocus: _toPrices, validate: () => null),
      ];

  /// Ancora o fields[] do envelope 400/409 no campo (409 `GTIN_TAKEN` com
  /// o id do outro produto na frase — PROD.E2.P3).
  Future<void> showServerFieldError(Failure failure) => showServerFieldFeedback(
      context, gtinTakenFailure(failure), _pendencyFields);

  Future<void> _save() async {
    if (!await ensureNoPendency(context, _pendencyFields)) return;
    widget.onSave(MerchandiseSaveRequested(
      editingId: _editing?.id,
      input: MerchandiseInput(
        identifier:       _optionalUnmasked('identifier', _identifier),
        description:      _unmasked('description', _description),
        kind:             _kind,
        categoryId:       _categoryId!,
        financialPlansId: _financialPlansId,
        brandId:          _brandId!,
        active:           _active,
        note:             _optionalUnmasked('note', _note),
        ncm:              _optionalUnmasked('ncm', _ncm),
        cest:             _optionalUnmasked('cest', _cest),
        origin:           _origin,
        purpose:          _purpose,
        baseUnit: MerchandiseBaseUnitInput(
          measureId: _measureId!,
          packageId: _packageId,
          gtin:      _optionalUnmasked('gtin', _gtin),
        ),
        // TODAS as linhas da grade viajam (priceTag null = a API remove).
        prices: [
          for (final row in _priceRows)
            MerchandisePriceInput(
              priceListId:  row.priceListId,
              priceTag:     parseDecimalPtBr(
                  _priceControllers[row.priceListId]!.text),
              aliqKickback: parseDecimalPtBr(
                  _commissionControllers[row.priceListId]!.text),
            ),
        ],
      ),
    ));
  }

  Future<void> _confirmDelete() async {
    final decision = await askDecision(
      context,
      message: 'register.confirmDelete'.tr(),
      yesLabel: 'register.delete'.tr(),
    );
    if (decision == SetesDecision.yes) widget.onDelete?.call();
  }

  Widget _radio(String label, String value, Map<String, String> options,
          ValueChanged<String> onChanged) =>
      SetesRadioGroup<String>(
        label: label,
        value: value,
        options: [
          for (final e in options.entries)
            SetesRadioOption(value: e.key, label: e.value),
        ],
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      );

  Widget _buildMainTab() {
    var order = 0;
    Widget field(Widget child) => FocusTraversalOrder(
        order: NumericFocusOrder((++order).toDouble()), child: child);
    const gap = SizedBox(height: 16);

    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          field(SetesTextField(
            label: _label('identifier', 'forms.merchandise.identifier'),
            hint: 'forms.merchandise.identifierHint'.tr(),
            controller: _identifier,
            focusNode: _focus['identifier'],
            fieldKey: _keys['identifier'],
            autofocus: true,
            textInputAction: TextInputAction.next,
            validator: (v) => _validateOptionalText(
                'identifier', 'forms.merchandise.identifier', v),
            inputFormatters: _formatters(
                'identifier', [LengthLimitingTextInputFormatter(50)]),
          )),
          gap,
          field(SetesTextField(
            label: _label('description', 'forms.merchandise.description'),
            controller: _description,
            focusNode: _focus['description'],
            fieldKey: _keys['description'],
            textInputAction: TextInputAction.next,
            validator: (v) => _validateRequiredText(
                'description', 'forms.merchandise.description', v),
            inputFormatters: _formatters(
                'description', [LengthLimitingTextInputFormatter(100)]),
          )),
          gap,
          _radio('forms.merchandise.kind'.tr(), _kind, {
            'P': 'forms.merchandise.kindP'.tr(),
            'M': 'forms.merchandise.kindM'.tr(),
          }, (v) => setState(() => _kind = v)),
          gap,
          SetesLookupField(
            label: _label('tb_category_id', 'forms.merchandise.category'),
            display: _categoryDisplay,
            onSearch: _pickCategory,
          ),
          gap,
          SetesLookupField(
            label: _label('tb_brand_id', 'forms.merchandise.brand'),
            display: _brandDisplay,
            onSearch: _pickBrand,
          ),
          gap,
          SetesLookupField(
            label: _label(
                'tb_financial_plans_id', 'forms.merchandise.financialPlan'),
            display: _financialPlansDisplay,
            onSearch: _pickFinancialPlan,
            onClear: () => setState(() {
              _financialPlansId = null;
              _financialPlansDisplay = '';
            }),
          ),
          gap,
          SetesText('forms.merchandise.baseUnit'.tr(),
              style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          SetesLookupField(
            label: _label('tb_measure_id', 'forms.merchandise.measure'),
            display: _measureDisplay,
            onSearch: _pickMeasure,
          ),
          gap,
          SetesLookupField(
            label: _label('tb_package_id', 'forms.merchandise.package'),
            display: _packageDisplay,
            onSearch: _pickPackage,
            onClear: () => setState(() {
              _packageId = null;
              _packageDisplay = '';
            }),
          ),
          gap,
          field(SetesTextField(
            label: _label('gtin', 'forms.merchandise.gtin'),
            hint: 'forms.merchandise.gtinHint'.tr(),
            controller: _gtin,
            focusNode: _focus['baseUnit.gtin'],
            fieldKey: _keys['baseUnit.gtin'],
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            validator: _validateGtin,
            inputFormatters: _formatters('gtin', [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(14),
            ]),
          )),
          gap,
          _radio(_label('active', 'forms.merchandise.active'), _active, {
            'S': 'register.yes'.tr(),
            'N': 'register.no'.tr(),
          }, (v) => setState(() => _active = v)),
          gap,
          field(SetesTextField(
            label: _label('note', 'forms.merchandise.note'),
            controller: _note,
            focusNode: _focus['note'],
            fieldKey: _keys['note'],
            maxLines: 4,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            validator: (v) =>
                _validateOptionalText('note', 'forms.merchandise.note', v),
            inputFormatters: _formatters(
                'note', [LengthLimitingTextInputFormatter(4000)]),
          )),
        ],
      ),
    );
  }

  /// Selo derivado do CEST (R5-Q5) com o texto da RF-NFE-08: o CEST indica
  /// mercadoria PASSÍVEL de ST — nunca "tem ST" (decisão do Valdo, 2026-11-20).
  bool get _stSeal => SetesValidators.isCest(_cest.text.trim());

  Widget _buildFiscalTab() {
    final theme = Theme.of(context);
    var order = 0;
    Widget field(Widget child) => FocusTraversalOrder(
        order: NumericFocusOrder((++order).toDouble()), child: child);
    const gap = SizedBox(height: 16);

    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          field(SetesTextField(
            label: _label('ncm', 'forms.merchandise.ncm'),
            hint: 'forms.merchandise.ncmHint'.tr(),
            controller: _ncm,
            focusNode: _focus['ncm'],
            fieldKey: _keys['ncm'],
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            validator: _validateNcm,
            inputFormatters: _formatters('ncm', [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(8),
            ]),
          )),
          gap,
          field(SetesTextField(
            label: _label('cest', 'forms.merchandise.cest'),
            hint: 'forms.merchandise.cestHint'.tr(),
            controller: _cest,
            focusNode: _focus['cest'],
            fieldKey: _keys['cest'],
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            validator: _validateCest,
            inputFormatters: _formatters('cest', [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(7),
            ]),
          )),
          if (_stSeal)
            Padding(
              key: const ValueKey('merchandise-st-seal'),
              padding: const EdgeInsets.only(top: 6, left: 12),
              child: Row(
                children: [
                  SetesIcon(Icons.info_outline,
                      size: 18, color: theme.colorScheme.primary),
                  const SizedBox(width: 6),
                  Flexible(
                    child: SetesText('forms.merchandise.stSeal'.tr(),
                        style: theme.textTheme.bodySmall),
                  ),
                ],
              ),
            ),
          gap,
          SetesLookupField(
            label: _label('source', 'forms.merchandise.origin'),
            display: _originLabel(_origin),
            onSearch: _pickOrigin,
          ),
          gap,
          SetesLookupField(
            label: _label('kind_tributary', 'forms.merchandise.purpose'),
            display: _purposeLabel(_purpose),
            onSearch: _pickPurpose,
          ),
        ],
      ),
    );
  }

  /// Grade de preços (D-PR9): uma linha por tabela viva — valor e comissão.
  Widget _buildPricesTab() {
    if (_priceRows.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: SetesText('forms.merchandise.noPriceLists'.tr()),
        ),
      );
    }
    var order = 0;
    Widget field(Widget child) => FocusTraversalOrder(
        order: NumericFocusOrder((++order).toDouble()), child: child);

    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _priceRows.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (context, i) {
          final row = _priceRows[i];
          final last = i == _priceRows.length - 1;
          return Row(
            children: [
              SetesRowCode('${row.priceListId}',
                  widest: SetesRowCode.widestOf(
                      _priceRows.map((other) => '${other.priceListId}'))),
              const SizedBox(width: 12),
              Expanded(child: SetesText(row.priceListDescription ?? '')),
              const SizedBox(width: 12),
              SizedBox(
                width: 160,
                child: field(SetesTextField(
                  label: 'forms.merchandise.priceTag'.tr(),
                  controller: _priceControllers[row.priceListId],
                  focusNode: _gridFocus['prices.$i.priceTag'],
                  fieldKey: _gridKeys['prices.$i.priceTag'],
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  textInputAction: TextInputAction.next,
                  validator: _validatePrice,
                )),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 140,
                child: field(SetesTextField(
                  label: 'forms.merchandise.commission'.tr(),
                  hint: 'forms.merchandise.commissionHint'.tr(),
                  controller: _commissionControllers[row.priceListId],
                  focusNode: _gridFocus['prices.$i.aliqKickback'],
                  fieldKey: _gridKeys['prices.$i.aliqKickback'],
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  textInputAction:
                      last ? TextInputAction.done : TextInputAction.next,
                  validator: _validateCommission,
                )),
              ),
            ],
          );
        },
      ),
    );
  }

  void _navigate(String url, Object? title) =>
      (widget.navigate ?? _modularNavigate)(url, title);

  /// Painel de vínculos (D-PR25 §10.1/§10.5; PROD.E2.P4): só no produto já
  /// salvo; cartões desligados com edição pendente; "Unidades e GTIN" é
  /// sub-rota do próprio módulo (sempre visível); "Regras de tributação" é
  /// vinculada C pela rota do destino, visível se o usuário tem a tela
  /// (D-PV17 — menu ainda não carregado libera).
  Widget? _linkedPanel() {
    final editing = _editing;
    if (editing == null) return null;
    final pending = _pending;
    _drawnPending = pending;
    final links = widget.state.links;
    final id = editing.id;
    return LinkedPanel(cards: [
      LinkedCard(
        icon: Icons.qr_code_2,
        titleKey: 'forms.merchandise.tradeUnits.title',
        count: links?.tradeUnits,
        enabled: !pending,
        onOpen: () => _navigate('/home/merchandise/$id/trade-units', null),
      ),
      if (!CurrentInterface.menuLoaded ||
          CurrentInterface.byKey('tax-rules') != null)
        LinkedCard(
          icon: Icons.gavel_outlined,
          titleKey: 'menu.interfaces.tax-rules',
          count: links?.taxRules,
          enabled: !pending,
          onOpen: () => openLinkedInterface(
              'tax-rules', {'product': id}, '/home/merchandise/?id=$id',
              navigate: _navigate),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) => RegisterFormShell(
        // D-PV2: o onDelete só chega na EDIÇÃO (salvar novo pede INSERIR)
        creating: widget.onDelete == null,
        title: widget.title,
        saving: widget.state.saving,
        onBack: widget.onBack,
        onSave: _save,
        onDelete: widget.onDelete != null ? _confirmDelete : null,
        linkedPanel: _linkedPanel(),
        child: Column(
          children: [
            SetesTabBar(
              controller: _tabs,
              tabs: [
                SetesTab(text: 'forms.merchandise.tabMain'.tr()),
                SetesTab(text: 'forms.merchandise.tabFiscal'.tr()),
                SetesTab(text: 'forms.merchandise.tabPrices'.tr()),
              ],
            ),
            Expanded(
              child: SetesTabBarView(
                controller: _tabs,
                children: [
                  _buildMainTab(),
                  _buildFiscalTab(),
                  _buildPricesTab(),
                ],
              ),
            ),
          ],
        ),
      );
}

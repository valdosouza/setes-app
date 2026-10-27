import 'package:core/core.dart';
import 'package:easy_localization/easy_localization.dart';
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
import '../../../../shared/register/register_search_page.dart';
import '../../../../shared/search/search_criteria_datasource.dart';
import '../../../../shared/search/search_criterion.dart';
import '../../data/datasource/service_lookup_datasource.dart';
import '../../domain/entity/service_entity.dart';
import '../../domain/service_ibscbs_rules.dart';
import '../bloc/service_bloc.dart';

/// Tela de Serviços — interface 'services' (prompt_modulo_services.md,
/// D1–D7). Lista = descrição + identificador/categoria + situação. Form em
/// TRÊS abas (grupos naturais): Principal (identificador, descrição,
/// categoria e plano financeiro por lookup, flags S/N, observação),
/// Preços (GRADE: uma linha por tabela de preço viva com o valor — D4/D7;
/// a API sincroniza a tb_price na mesma transação) e IBS/CBS (fase IBS/CBS,
/// D-IB6: NBS + classificação cClassTrib/cIndOp por lista de apoio, CST
/// derivado só exibido; a API confere vigência/aceitação na NFS-e).
///
/// Feedback 100% via PONTE (Framework de Mensagens): validação
/// uma-pendência-por-vez (R3) trocando para a aba do campo, fields[] do
/// servidor ancorado no campo (path do payload — `prices.0.priceTag`),
/// exclusão via decisão tipada (R4). Catálogo de campos aplicado pelo
/// FieldConfigLoader (caption/required/mask do cliente).
class ServicePage extends StatefulWidget {
  const ServicePage({required this.title, super.key});

  /// Nome da interface no menu (trCatalog) — título das duas telas.
  final String title;

  @override
  State<ServicePage> createState() => _ServicePageState();
}

class _ServicePageState extends State<ServicePage> with FieldConfigLoader {
  late final ServiceBloc _bloc;
  late final ServiceLookupDatasource _lookup;
  late final SearchCriteriaDatasource _searchDatasource;

  /// Critérios da pesquisa avançada servidos pela API (D-BA2). Falha ao
  /// carregar = lista sem o botão (a tela nunca quebra por isso).
  List<SearchCriterion> _searchCriteria = const [];

  /// Acesso ao estado do form híbrido: ancora o fields[] do servidor no
  /// campo. O form só está montado no modo formulário.
  final _formViewKey = GlobalKey<_ServiceFormViewState>();

  @override
  void initState() {
    super.initState();
    _bloc = Modular.get<ServiceBloc>()..add(const ServiceListRequested(''));
    _lookup = Modular.get<ServiceLookupDatasource>();
    _searchDatasource = Modular.get<SearchCriteriaDatasource>();
    _loadSearchCriteria();
    loadFieldConfig('services'); // engine de campos configuráveis
  }

  Future<void> _loadSearchCriteria() async {
    try {
      final criteria = await _searchDatasource.criteria();
      if (mounted) setState(() => _searchCriteria = criteria);
    } catch (_) {
      // sem critérios = sem botão; o filtro rápido segue funcionando
    }
  }

  Widget _buildSearch(ServiceListState state) =>
      RegisterSearchPage<ServiceListItem>(
        title: 'register.listTitle'.tr(args: [widget.title]),
        configModuleKey: 'services',
        items: state.items,
        loading: state.loading,
        avatarBuilder: (s) => '${s.id}',
        rowBuilder: (s) => [
          s.description,
          'forms.services.identifierRow'.tr(args: [
            s.identifier,
            s.categoryDescription ?? '',
          ]),
          s.active == 'S'
              ? 'forms.services.activeRow'.tr()
              : 'forms.services.inactiveRow'.tr(),
        ],
        columns: [
          SetesListColumn('forms.services.description'.tr()),
          SetesListColumn('forms.services.identifier'.tr()),
          SetesListColumn('register.colStatus'.tr(),
              kind: SetesColumnKind.status),
        ],
        page: state.page,
        pageSize: state.pageSize,
        total: state.total,
        onPageChanged: (page) =>
            _bloc.add(ServiceListRequested(state.filter, page: page)),
        onPageSizeChanged: (size) =>
            _bloc.add(ServiceListRequested(state.filter, pageSize: size)),
        filter: state.filter,
        onFilterChanged: (filter) => _bloc.add(ServiceListRequested(filter)),
        // Pesquisa avançada (D-BA9): critérios novos voltam à página 1 e
        // somam em E com o filtro rápido corrente (D-BA6).
        searchCriteria: _searchCriteria,
        searchDatasource: _searchDatasource,
        criteriaValues: state.criteria,
        onCriteriaChanged: (criteria) => _bloc
            .add(ServiceListRequested(state.filter, criteria: criteria)),
        onNew: () => _bloc.add(const ServiceNewPressed()),
        onView: (s) => _bloc.add(ServiceEditPressed(s.id)),
      );

  Widget _buildForm(ServiceFormState state) => _ServiceFormView(
        key: _formViewKey,
        title: widget.title,
        state: state,
        datasource: _lookup,
        fieldConfig: fieldConfig,
        onSave: (event) => _bloc.add(event),
        onBack: () => _bloc.add(const ServiceBackToListPressed()),
        onDelete: state.editing == null
            ? null
            : () => _bloc.add(ServiceDeleteRequested(state.editing!.id)),
      );

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<ServiceBloc, ServiceState>(
        bloc: _bloc,
        listenWhen: (_, current) =>
            current is ServiceActionSuccess || current is ServiceActionFailure,
        listener: (context, state) {
          if (state is ServiceActionSuccess) {
            showSuccessFeedback(context, state.messageKey);
            return;
          }
          final failure = (state as ServiceActionFailure).failure;
          final form = _formViewKey.currentState;
          if (failure.fields.isNotEmpty && form != null) {
            form.showServerFieldError(failure);
          } else {
            showFailureFeedback(context, failure);
          }
        },
        buildWhen: (_, current) =>
            current is ServiceListState || current is ServiceFormState,
        builder: (context, state) => switch (state) {
          ServiceFormState() => _buildForm(state),
          ServiceListState() => _buildSearch(state),
          _ => _buildSearch(const ServiceListState(loading: true)),
        },
      );
}

/// Valor decimal digitado no padrão pt-BR ("1.234,56") → double
/// (null quando vazio ou inválido).
double? _parseDecimal(String text) {
  final t = text.trim();
  if (t.isEmpty) return null;
  return double.tryParse(t.replaceAll('.', '').replaceAll(',', '.'));
}

/// double → texto pt-BR com 2 casas ('' para null).
String _formatDecimal(double? value) =>
    value == null ? '' : value.toStringAsFixed(2).replaceAll('.', ',');

/// Form do serviço (SetesFormShell + TabBar): Principal × Preços.
class _ServiceFormView extends StatefulWidget {
  const _ServiceFormView({
    required this.title,
    required this.state,
    required this.datasource,
    required this.fieldConfig,
    required this.onSave,
    required this.onBack,
    required this.onDelete,
    super.key,
  });

  final String title;
  final ServiceFormState state;
  final ServiceLookupDatasource datasource;

  /// Catálogo resolvido da interface (tb_interface_has_field × cliente).
  final List<FieldConfigEntity> fieldConfig;
  final void Function(ServiceSaveRequested event) onSave;
  final VoidCallback onBack;
  final VoidCallback? onDelete;

  @override
  State<_ServiceFormView> createState() => _ServiceFormViewState();
}

class _ServiceFormViewState extends State<_ServiceFormView>
    with SingleTickerProviderStateMixin {
  static const _tabMain = 0;
  static const _tabPrices = 1;
  static const _tabIbscbs = 2;

  late final TabController _tabs = TabController(length: 3, vsync: this);

  late final TextEditingController _identifier;
  late final TextEditingController _description;
  late final TextEditingController _note;

  /// CST do IBS/CBS — SOMENTE LEITURA, derivado do cClassTrib escolhido.
  late final TextEditingController _cst;

  /// Grade de preços: uma linha por tabela viva (ordem da API); o valor
  /// digitado mora no controller da linha.
  late final List<ServicePrice> _priceRows;
  final Map<int, TextEditingController> _priceControllers = {};
  final Map<int, FocusNode> _priceFocus = {};
  final Map<int, GlobalKey<FormFieldState<String>>> _priceKeys = {};

  // R3: foco programático + marca inline SÓ do campo pendente.
  final _focus = {for (final name in _fieldNames) name: FocusNode()};
  final _keys = {
    for (final name in _fieldNames) name: GlobalKey<FormFieldState<String>>(),
  };

  /// Nomes do PAYLOAD (camelCase) dos campos de texto — casam com o
  /// fields[] do servidor (DTO Zod do módulo services).
  static const _fieldNames = ['identifier', 'description', 'note'];

  /// Lookups — id salvo, descrição exibida.
  int? _categoryId;
  String _categoryDisplay = '';
  int? _financialPlansId;
  String _financialPlansDisplay = '';

  /// Regra de Tributação de Serviço (D1 — FK literal; opcional).
  int? _serviceTaxRuleId;
  String _serviceTaxRuleDisplay = '';

  /// Flags S/N (D2: todas expostas).
  String _active = 'S';
  String _promotion = 'N';
  String _highlights = 'N';
  String _published = 'N';

  /// Fase IBS/CBS (D-IB6) — CÓDIGO OFICIAL salvo (texto, zero à esquerda
  /// importa), descrição exibida. Os dois da classificação vão JUNTOS.
  String? _nbs;
  String _nbsDisplay = '';
  /// D-IB40: a NBS gravada segue na lista oficial? (do GET; escolher outra =
  /// aceita; limpar = sem selo) — false mostra o selo sob a NBS.
  bool? _nbsAcceptedToday;
  String? _classificationCode;
  String _classificationDisplay = '';
  /// Vigência da classificação escolhida (D-IB29 — exibida sob o campo).
  String? _classificationValidFrom;
  String? _classificationValidUntil;
  /// D-IB37: a classificação GRAVADA é aceita hoje? (do GET; escolher na
  /// lista = aceita; limpar = sem selo). false mostra o selo.
  bool? _classificationAcceptedToday;
  /// Idem para o cIndOp (o selo aponta o código que deixou de ser aceito).
  bool? _placeIndicatorAcceptedToday;
  String? _placeIndicatorCode;
  String _placeIndicatorDisplay = '';

  ServiceFull? get _editing => widget.state.editing;

  @override
  void initState() {
    super.initState();
    final editing = _editing;
    _identifier  = TextEditingController(text: editing?.identifier ?? '');
    _description = TextEditingController(text: editing?.description ?? '');
    _note        = TextEditingController(text: editing?.note ?? '');
    _categoryId             = editing?.categoryId;
    _categoryDisplay        = editing?.categoryDescription ?? '';
    _financialPlansId       = editing?.financialPlansId;
    _financialPlansDisplay  = editing?.financialPlansDescription ?? '';
    _serviceTaxRuleId       = editing?.serviceTaxRuleId;
    _serviceTaxRuleDisplay  = editing?.serviceTaxRuleLabel ?? '';
    _active     = editing?.active ?? 'S';
    _promotion  = editing?.promotion ?? 'N';
    _highlights = editing?.highlights ?? 'N';
    _published  = editing?.published ?? 'N';

    final ibscbs = editing?.ibscbs;
    _nbs                   = editing?.nbs;
    _nbsDisplay            = editing?.nbsDisplay ?? '';
    _nbsAcceptedToday      = editing?.nbsAcceptedToday;
    _classificationCode    = ibscbs?.classificationCode;
    _classificationDisplay = ibscbs?.classificationDisplay ?? '';
    _classificationValidFrom  = ibscbs?.validFrom;
    _classificationValidUntil = ibscbs?.validUntil;
    // por componente; API antiga (só o par) = o selo fica na classificação
    _classificationAcceptedToday =
        ibscbs?.classificationAcceptedToday ?? ibscbs?.acceptedToday;
    _placeIndicatorAcceptedToday = ibscbs?.placeIndicatorAcceptedToday;
    _placeIndicatorCode    = ibscbs?.placeIndicatorCode;
    _placeIndicatorDisplay = ibscbs?.placeIndicatorDisplay ?? '';
    _cst = TextEditingController(text: ibscbs?.cst ?? '');

    _priceRows = widget.state.prices;
    for (final row in _priceRows) {
      _priceControllers[row.priceListId] =
          TextEditingController(text: _formatDecimal(row.priceTag));
      _priceFocus[row.priceListId] = FocusNode();
      _priceKeys[row.priceListId] = GlobalKey<FormFieldState<String>>();
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    _identifier.dispose();
    _description.dispose();
    _note.dispose();
    _cst.dispose();
    for (final node in _focus.values) {
      node.dispose();
    }
    for (final controller in _priceControllers.values) {
      controller.dispose();
    }
    for (final node in _priceFocus.values) {
      node.dispose();
    }
    super.dispose();
  }

  // ------------------------------------------------------------------
  // Lookups (skill campo-lookup-fk.md): usuário nunca digita id.
  // ------------------------------------------------------------------

  Future<void> _pickCategory() async {
    final picked = await showSetesLookup<ServiceLookup>(
      context: context,
      title: 'lookup.categories'.tr(),
      filterHint: 'register.filterHint'.tr(),
      emptyText: 'register.emptyList'.tr(),
      onSearch: widget.datasource.categories,
      itemId: (c) => c.id,
      itemLabel: (c) => c.display,
    );
    if (picked != null) {
      setState(() {
        _categoryId = picked.id;
        _categoryDisplay = picked.display;
      });
    }
  }

  Future<void> _pickFinancialPlan() async {
    final picked = await showSetesLookup<ServiceLookup>(
      context: context,
      title: 'lookup.financialPlans'.tr(),
      filterHint: 'register.filterHint'.tr(),
      emptyText: 'register.emptyList'.tr(),
      onSearch: widget.datasource.financialPlans,
      itemId: (f) => f.id,
      itemLabel: (f) => f.display,
    );
    if (picked != null) {
      setState(() {
        _financialPlansId = picked.id;
        _financialPlansDisplay = picked.display;
      });
    }
  }

  Future<void> _pickServiceTaxRule() async {
    final picked = await showSetesLookup<ServiceLookup>(
      context: context,
      title: 'forms.services.serviceTaxRuleLookupTitle'.tr(),
      filterHint: 'register.filterHint'.tr(),
      emptyText: 'register.emptyList'.tr(),
      onSearch: widget.datasource.taxRules,
      itemId: (r) => r.id,
      itemLabel: (r) => r.display,
    );
    if (picked != null) {
      setState(() {
        _serviceTaxRuleId = picked.id;
        _serviceTaxRuleDisplay = picked.display;
      });
    }
  }

  // Fase IBS/CBS (D-IB6): listas do catálogo central servidas pelo PRÓPRIO
  // módulo (/api/services/*). Chave = CÓDIGO OFICIAL em texto: o avatar
  // mostra um prefixo legível (capítulo da NBS, CST, grupo do cIndOp) e a
  // linha traz o código inteiro + descrição formatados pela API.

  Future<void> _pickNbs() async {
    final picked = await showSetesLookup<ServiceCodeLookup>(
      context: context,
      title: 'forms.services.nbsLookupTitle'.tr(),
      filterHint: 'forms.services.nbsFilterHint'.tr(),
      emptyText: 'register.emptyList'.tr(),
      onSearch: widget.datasource.nbs,
      itemId: (n) => int.tryParse(n.code) ?? 0,
      itemAvatar: (n) => nbsAvatar(n.code),
      itemLabel: (n) => n.display,
    );
    if (picked != null) {
      setState(() {
        _nbs = picked.code;
        _nbsDisplay = picked.display;
        _nbsAcceptedToday = true; // a lista só oferece NBS da lista oficial
      });
    }
  }

  Future<void> _pickClassification() async {
    final picked = await showSetesLookup<ServiceCodeLookup>(
      context: context,
      title: 'forms.services.ibscbsClassificationLookupTitle'.tr(),
      filterHint: 'register.filterHint'.tr(),
      emptyText: 'register.emptyList'.tr(),
      onSearch: widget.datasource.ibscbsClassifications,
      itemId: (c) => int.tryParse(c.code) ?? 0,
      itemAvatar: (c) => deriveIbscbsCst(c.code),
      // D-IB29: a que só começa depois de hoje avisa "(vale a partir de …)" (texto da tela — i18n)
      itemLabel: (c) {
        final future = ibscbsFutureValidity(c.validFrom, DateTime.now());
        return future == null
            ? c.display
            : '${c.display} (${future.key.tr(args: future.args)})';
      },
    );
    if (picked != null) {
      setState(() {
        _classificationCode = picked.code;
        _classificationDisplay = picked.display;
        _classificationValidFrom = picked.validFrom;
        _classificationValidUntil = picked.validUntil;
        _classificationAcceptedToday = true; // a lista só oferece o que o cadastro aceita
        _cst.text = deriveIbscbsCst(picked.code);
      });
    }
  }

  Future<void> _pickPlaceIndicator() async {
    final picked = await showSetesLookup<ServiceCodeLookup>(
      context: context,
      title: 'forms.services.ibscbsPlaceIndicatorLookupTitle'.tr(),
      filterHint: 'register.filterHint'.tr(),
      emptyText: 'register.emptyList'.tr(),
      onSearch: widget.datasource.ibscbsPlaceIndicators,
      itemId: (p) => int.tryParse(p.code) ?? 0,
      itemAvatar: (p) => placeIndicatorAvatar(p.code),
      itemLabel: (p) => p.display,
    );
    if (picked != null) {
      setState(() {
        _placeIndicatorCode = picked.code;
        _placeIndicatorDisplay = picked.display;
        _placeIndicatorAcceptedToday = true; // a lista só oferece o que o cadastro aceita
      });
    }
  }

  // ------------------------------------------------------------------
  // Catálogo de campos: caption/required/mask do cliente.
  // ------------------------------------------------------------------

  FieldConfigEntity? _cfg(String field) =>
      fieldConfigOf(widget.fieldConfig, field);

  String _label(String field, String i18nKey) =>
      _cfg(field)?.caption ?? i18nKey.tr();

  bool _requiredCfg(String field) => _cfg(field)?.required ?? false;

  List<TextInputFormatter> _formatters(
      String field, TextInputFormatter fallback) {
    final mask = _cfg(field)?.mask;
    return [mask == null ? fallback : SetesMaskFormatter(mask)];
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

  // ------------------------------------------------------------------
  // Validação (R3/R6): DTO Zod (identifier ≤50 opcional, description
  // 1..100, categoryId obrigatório, note ≤4000, priceTag ≥ 0 ou null) +
  // catálogo do cliente.
  // ------------------------------------------------------------------

  String? _validateRequiredText(String field, String i18nKey, String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) {
      return 'register.requiredField'.tr(args: [_label(field, i18nKey)]);
    }
    return _maskError(field, text);
  }

  String? _validateOptionalText(String field, String i18nKey, String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) {
      return _requiredCfg(field)
          ? 'register.requiredField'.tr(args: [_label(field, i18nKey)])
          : null;
    }
    return _maskError(field, text);
  }

  /// Preço da grade: vazio = sem preço (ok); preenchido = decimal ≥ 0.
  String? _validatePrice(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    final parsed = _parseDecimal(text);
    return parsed == null || parsed < 0
        ? 'forms.services.priceInvalid'.tr()
        : null;
  }

  void _toMain() => _tabs.animateTo(_tabMain);
  void _toPrices() => _tabs.animateTo(_tabPrices);
  void _toIbscbs() => _tabs.animateTo(_tabIbscbs);

  /// Campos NA ORDEM da tela (R3). Os names casam com o payload da API —
  /// é por eles que o fields[] do servidor ancora no campo; cada campo
  /// troca para a própria aba antes do foco.
  List<PendencyField> get _pendencyFields => [
        _text('identifier', _toMain, () => _validateOptionalText(
            'identifier', 'forms.services.identifier', _identifier.text)),
        _text('description', _toMain, () => _validateRequiredText(
            'description', 'forms.services.description', _description.text)),
        PendencyField(
          name: 'categoryId',
          beforeFocus: _toMain,
          validate: () => _categoryId == null
              ? 'register.requiredField'.tr(
                  args: [_label('tb_category_id', 'forms.services.category')])
              : null,
        ),
        PendencyField(
          name: 'financialPlansId',
          beforeFocus: _toMain,
          validate: () => _financialPlansId == null &&
                  _requiredCfg('tb_financial_plans_id')
              ? 'register.requiredField'.tr(args: [
                  _label('tb_financial_plans_id',
                      'forms.services.financialPlan')
                ])
              : null,
        ),
        PendencyField(
          name: 'serviceTaxRuleId',
          beforeFocus: _toMain,
          validate: () => _serviceTaxRuleId == null &&
                  _requiredCfg('tb_service_tax_rule_id')
              ? 'register.requiredField'.tr(args: [
                  _label('tb_service_tax_rule_id',
                      'forms.services.serviceTaxRule')
                ])
              : null,
        ),
        PendencyField(name: 'active', beforeFocus: _toMain, validate: () => null),
        PendencyField(
            name: 'promotion', beforeFocus: _toMain, validate: () => null),
        PendencyField(
            name: 'highlights', beforeFocus: _toMain, validate: () => null),
        PendencyField(
            name: 'published', beforeFocus: _toMain, validate: () => null),
        _text('note', _toMain, () => _validateOptionalText(
            'note', 'forms.services.note', _note.text)),
        // Grade: path do payload (`prices.<i>.priceTag`) casa EXATO com o
        // fields[] do Zod; 'prices' pega o refine (tabela duplicada) e a
        // checagem de FK da API.
        for (var i = 0; i < _priceRows.length; i++)
          PendencyField(
            name: 'prices.$i.priceTag',
            beforeFocus: _toPrices,
            focusNode: _priceFocus[_priceRows[i].priceListId],
            fieldKey: _priceKeys[_priceRows[i].priceListId],
            validate: () => _validatePrice(
                _priceControllers[_priceRows[i].priceListId]!.text),
          ),
        PendencyField(
            name: 'prices', beforeFocus: _toPrices, validate: () => null),
        // Aba IBS/CBS: names = paths do payload/fields[] da API (`nbs`,
        // `ibscbs.classificationCode`, `ibscbs.placeIndicatorCode`; `ibscbs`
        // pega erro do objeto inteiro). Regra local: o par vai JUNTO.
        PendencyField(
          name: 'nbs',
          beforeFocus: _toIbscbs,
          validate: () => _nbs == null && _requiredCfg('nbs')
              ? 'register.requiredField'
                  .tr(args: [_label('nbs', 'forms.services.nbs')])
              : null,
        ),
        // Catálogo do cliente (seed sql/62) pode APERTAR os dois códigos — a
        // API confere pelo mesmo caminho (SERVICE_FIELD_PATHS).
        PendencyField(
          name: 'ibscbs.classificationCode',
          beforeFocus: _toIbscbs,
          validate: () =>
              ibscbsClassificationPendency(
                  _classificationCode, _placeIndicatorCode) ??
              (_classificationCode == null &&
                      _requiredCfg('classification_code')
                  ? 'register.requiredField'.tr(args: [
                      _label('classification_code',
                          'forms.services.ibscbsClassification')
                    ])
                  : null),
        ),
        PendencyField(
          name: 'ibscbs.placeIndicatorCode',
          beforeFocus: _toIbscbs,
          validate: () =>
              ibscbsPlaceIndicatorPendency(
                  _classificationCode, _placeIndicatorCode) ??
              (_placeIndicatorCode == null &&
                      _requiredCfg('place_indicator_code')
                  ? 'register.requiredField'.tr(args: [
                      _label('place_indicator_code',
                          'forms.services.ibscbsPlaceIndicator')
                    ])
                  : null),
        ),
        PendencyField(
            name: 'ibscbs', beforeFocus: _toIbscbs, validate: () => null),
      ];

  PendencyField _text(
          String name, VoidCallback beforeFocus, String? Function() validate) =>
      PendencyField(
        name: name,
        beforeFocus: beforeFocus,
        focusNode: _focus[name],
        fieldKey: _keys[name],
        validate: validate,
      );

  /// Ancora o fields[] do envelope 400/409 no campo (chamado pelo listener
  /// do bloc via GlobalKey).
  Future<void> showServerFieldError(Failure failure) =>
      showServerFieldFeedback(context, failure, _pendencyFields);

  Future<void> _save() async {
    if (!await ensureNoPendency(context, _pendencyFields)) return;
    widget.onSave(ServiceSaveRequested(
      editingId: _editing?.id,
      input: ServiceInput(
        identifier:       _optionalUnmasked('identifier', _identifier),
        description:      _unmasked('description', _description),
        categoryId:       _categoryId!,
        financialPlansId: _financialPlansId,
        serviceTaxRuleId: _serviceTaxRuleId,
        promotion:        _promotion,
        highlights:       _highlights,
        published:        _published,
        active:           _active,
        note:             _optionalUnmasked('note', _note),
        // TODAS as linhas da grade viajam (priceTag null = a API remove).
        prices: [
          for (final row in _priceRows)
            ServicePriceInput(
              priceListId: row.priceListId,
              priceTag: _parseDecimal(
                  _priceControllers[row.priceListId]!.text),
            ),
        ],
        // SEMPRE enviados com o estado da tela (null = a API remove).
        nbs: nbsInputOf(_nbs),
        ibscbs: ibscbsInputOf(_classificationCode, _placeIndicatorCode),
      ),
    ));
  }

  /// Exclusão confirmada via decisão TIPADA da ponte (R4).
  Future<void> _confirmDelete() async {
    final decision = await askDecision(
      context,
      message: 'register.confirmDelete'.tr(),
      yesLabel: 'register.delete'.tr(),
    );
    if (decision == SetesDecision.yes) widget.onDelete?.call();
  }

  Widget _snRadio(String field, String i18nKey, String value,
          ValueChanged<String> onChanged) =>
      SetesRadioGroup<String>(
        label: _label(field, i18nKey),
        value: value,
        options: [
          SetesRadioOption(value: 'S', label: 'register.yes'.tr()),
          SetesRadioOption(value: 'N', label: 'register.no'.tr()),
        ],
        onChanged: (v) => onChanged(v ?? 'N'),
      );

  Widget _buildMainTab() {
    // Tabulação: Tab só nos campos editáveis na ordem declarada; lookups
    // e radios ficam fora da sequência.
    // Grade responsiva (densidade, 2026-10-20): identificador e listas de
    // apoio em um terço, descrição em meia linha; radios e observação na
    // linha inteira.
    var order = 0;
    SetesFormGridItem field(Widget child,
            {SetesFieldSize size = SetesFieldSize.large}) =>
        SetesFormGridItem(
          size: size,
          child: FocusTraversalOrder(
              order: NumericFocusOrder((++order).toDouble()), child: child),
        );
    const medium = SetesFieldSize.medium;
    const full = SetesFieldSize.full;

    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SetesFormGrid(items: [
            field(SetesTextField(
              label: _label('identifier', 'forms.services.identifier'),
              hint: 'forms.services.identifierHint'.tr(),
              controller: _identifier,
              focusNode: _focus['identifier'],
              fieldKey: _keys['identifier'],
              autofocus: true,
              textInputAction: TextInputAction.next,
              validator: (v) => _validateOptionalText(
                  'identifier', 'forms.services.identifier', v),
              inputFormatters: _formatters(
                  'identifier', LengthLimitingTextInputFormatter(50)),
            ), size: medium),
            field(SetesTextField(
              label: _label('description', 'forms.services.description'),
              controller: _description,
              focusNode: _focus['description'],
              fieldKey: _keys['description'],
              textInputAction: TextInputAction.next,
              validator: (v) => _validateRequiredText(
                  'description', 'forms.services.description', v),
              inputFormatters: _formatters(
                  'description', LengthLimitingTextInputFormatter(100)),
            )),
            SetesFormGridItem(
              size: medium,
              child: SetesLookupField(
                label: _label('tb_category_id', 'forms.services.category'),
                display: _categoryDisplay,
                onSearch: _pickCategory,
              ),
            ),
            SetesFormGridItem(
              size: medium,
              child: SetesLookupField(
                label: _label(
                    'tb_financial_plans_id', 'forms.services.financialPlan'),
                display: _financialPlansDisplay,
                onSearch: _pickFinancialPlan,
                onClear: () => setState(() {
                  _financialPlansId = null;
                  _financialPlansDisplay = '';
                }),
              ),
            ),
            SetesFormGridItem(
              size: medium,
              child: SetesLookupField(
                label: _label(
                    'tb_service_tax_rule_id', 'forms.services.serviceTaxRule'),
                display: _serviceTaxRuleDisplay,
                onSearch: _pickServiceTaxRule,
                onClear: () => setState(() {
                  _serviceTaxRuleId = null;
                  _serviceTaxRuleDisplay = '';
                }),
              ),
            ),
            SetesFormGridItem(
              size: full,
              child: _snRadio('active', 'forms.services.active', _active,
                  (v) => setState(() => _active = v)),
            ),
            SetesFormGridItem(
              size: full,
              child: _snRadio(
                  'promotion',
                  'forms.services.promotion',
                  _promotion,
                  (v) => setState(() => _promotion = v)),
            ),
            SetesFormGridItem(
              size: full,
              child: _snRadio(
                  'highlights',
                  'forms.services.highlights',
                  _highlights,
                  (v) => setState(() => _highlights = v)),
            ),
            SetesFormGridItem(
              size: full,
              child: _snRadio(
                  'published',
                  'forms.services.published',
                  _published,
                  (v) => setState(() => _published = v)),
            ),
            field(SetesTextField(
              label: _label('note', 'forms.services.note'),
              controller: _note,
              focusNode: _focus['note'],
              fieldKey: _keys['note'],
              maxLines: 4,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              validator: (v) =>
                  _validateOptionalText('note', 'forms.services.note', v),
              inputFormatters: _formatters(
                  'note', LengthLimitingTextInputFormatter(4000)),
            ), size: full),
          ]),
        ],
      ),
    );
  }

  /// Grade de preços (D4/D7): uma linha por tabela de preço viva, valor
  /// decimal editável; vazio = sem preço nessa tabela.
  Widget _buildPricesTab() {
    if (_priceRows.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: SetesText('forms.services.noPriceLists'.tr()),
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
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              CircleAvatar(child: SetesText('${row.priceListId}')),
              const SizedBox(width: 12),
              Expanded(
                child: SetesText(row.priceListDescription ?? ''),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 180,
                child: field(SetesTextField(
                  label: 'forms.services.priceTag'.tr(),
                  controller: _priceControllers[row.priceListId],
                  focusNode: _priceFocus[row.priceListId],
                  fieldKey: _priceKeys[row.priceListId],
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  textInputAction:
                      last ? TextInputAction.done : TextInputAction.next,
                  validator: _validatePrice,
                )),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Aba IBS/CBS (fase IBS/CBS, D-IB6): o serviço PRESUME a NBS e a
  /// classificação (cClassTrib + cIndOp); o CST é derivado (só exibido).
  /// Tudo por lista de apoio — campos fora do Tab (lookup/readOnly).
  /// Algum selo da aba IBS/CBS ligado? (mesmas condições dos selos — o título da aba avisa
  /// quem está em outra aba; gate socrático do delta R5)
  bool get _ibscbsHasSeal =>
      (_nbs != null && _nbsAcceptedToday == false) ||
      (_classificationCode != null && _classificationAcceptedToday == false) ||
      (_placeIndicatorCode != null && _placeIndicatorAcceptedToday == false);

  /// D-IB37: selo sob o campo cujo código gravado deixou de ser aceito.
  Widget _notAcceptedSeal(ThemeData theme, String i18nKey) => Padding(
        padding: const EdgeInsets.only(top: 4, left: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.warning_amber_rounded,
                size: 18, color: theme.colorScheme.error),
            const SizedBox(width: 6),
            Flexible(
              child: SetesText(i18nKey.tr(),
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.error)),
            ),
          ],
        ),
      );

  Widget _buildIbscbsTab() {
    final theme = Theme.of(context);
    final validity = _classificationCode == null
        ? null
        : ibscbsValidity(_classificationValidFrom, _classificationValidUntil);
    // Grade responsiva (densidade, 2026-10-20): listas de apoio em um terço
    // (cada uma com o selo/vigência embaixo), CST derivado em um quarto;
    // os textos de ajuda na linha inteira.
    const medium = SetesFieldSize.medium;
    const full = SetesFieldSize.full;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SetesFormGrid(items: [
          SetesFormGridItem(
            size: full,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline,
                    size: 18, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Flexible(
                  child: SetesText('forms.services.ibscbsHelp'.tr(),
                      style: theme.textTheme.bodySmall),
                ),
              ],
            ),
          ),
          SetesFormGridItem(
            size: medium,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SetesLookupField(
                  label: _label('nbs', 'forms.services.nbs'),
                  display: _nbsDisplay,
                  onSearch: _pickNbs,
                  onClear: () => setState(() {
                    _nbs = null;
                    _nbsDisplay = '';
                    _nbsAcceptedToday = null;
                  }),
                ),
                if (_nbs != null && _nbsAcceptedToday == false)
                  _notAcceptedSeal(
                      theme, 'forms.services.ibscbsNbsNotAccepted'),
              ],
            ),
          ),
          SetesFormGridItem(
            size: medium,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SetesLookupField(
                  label: _label('classification_code',
                      'forms.services.ibscbsClassification'),
                  display: _classificationDisplay,
                  onSearch: _pickClassification,
                  onClear: () => setState(() {
                    _classificationCode = null;
                    _classificationDisplay = '';
                    _classificationValidFrom = null;
                    _classificationValidUntil = null;
                    _classificationAcceptedToday = null;
                    _cst.clear();
                  }),
                ),
                if (validity != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4, left: 12),
                    child: SetesText(validity.key.tr(args: validity.args),
                        style: theme.textTheme.bodySmall),
                  ),
                // D-IB37: selo — o código gravado deixou de ser aceito na NFS-e
                if (_classificationCode != null &&
                    _classificationAcceptedToday == false)
                  _notAcceptedSeal(theme, 'forms.services.ibscbsNotAccepted'),
              ],
            ),
          ),
          SetesFormGridItem(
            size: SetesFieldSize.small,
            child: SetesTextField(
              label: 'forms.services.ibscbsCst'.tr(),
              hint: 'forms.services.ibscbsCstHint'.tr(),
              controller: _cst,
              readOnly: true,
            ),
          ),
          SetesFormGridItem(
            size: medium,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SetesLookupField(
                  label: _label('place_indicator_code',
                      'forms.services.ibscbsPlaceIndicator'),
                  display: _placeIndicatorDisplay,
                  onSearch: _pickPlaceIndicator,
                  onClear: () => setState(() {
                    _placeIndicatorCode = null;
                    _placeIndicatorDisplay = '';
                    _placeIndicatorAcceptedToday = null;
                  }),
                ),
                if (_placeIndicatorCode != null &&
                    _placeIndicatorAcceptedToday == false)
                  _notAcceptedSeal(
                      theme, 'forms.services.ibscbsPlaceIndicatorNotAccepted'),
              ],
            ),
          ),
          SetesFormGridItem(
            size: full,
            child: SetesText('forms.services.ibscbsPairHint'.tr(),
                style: theme.textTheme.bodySmall),
          ),
        ]),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => SetesFormShell(
        title: widget.title,
        saving: widget.state.saving,
        onBack: widget.onBack,
        onSave: _save,
        onDelete: widget.onDelete != null ? _confirmDelete : null,
        child: Column(
          children: [
            TabBar(
              controller: _tabs,
              tabs: [
                Tab(text: 'forms.services.tabMain'.tr()),
                Tab(text: 'forms.services.tabPrices'.tr()),
                _ibscbsHasSeal
                    ? Tab(
                        child: Tooltip(
                          message: 'forms.services.ibscbsTabHasSeal'.tr(),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('forms.services.tabIbscbs'.tr()),
                              const SizedBox(width: 4),
                              Icon(Icons.warning_amber_rounded,
                                  size: 16,
                                  color: Theme.of(context).colorScheme.error),
                            ],
                          ),
                        ),
                      )
                    : Tab(text: 'forms.services.tabIbscbs'.tr()),
              ],
            ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [
                  _buildMainTab(),
                  _buildPricesTab(),
                  _buildIbscbsTab(),
                ],
              ),
            ),
          ],
        ),
      );
}

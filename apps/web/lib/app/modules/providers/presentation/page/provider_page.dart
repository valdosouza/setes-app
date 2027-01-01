import 'package:core/core.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:setes_widgets/setes_widgets.dart';

import '../../../../shared/entity/data/entity_by_document_datasource.dart';
import '../../../../shared/entity/domain/federal_id_check.dart';
import '../../../../shared/entity/domain/entity_tax.dart';
import '../../../../shared/feedback/feedback.dart';
import '../../../../shared/feedback/form_pendency.dart';
import '../../../../shared/entity/widgets/address_list_tab.dart';
import '../../../../shared/entity/widgets/entity_main_tab.dart';
import '../../../../shared/entity/widgets/own_establishment_frozen.dart';
import '../../../../shared/entity/widgets/entity_tax_tab.dart';
import '../../../../shared/entity/widgets/phone_list_tab.dart';
import '../../../../shared/entity/widgets/social_media_list_tab.dart';
import '../../../../shared/lookup/datasource/city_lookup_datasource.dart';
import '../../../../shared/lookup/datasource/country_lookup_datasource.dart';
import '../../../../shared/lookup/datasource/state_lookup_datasource.dart';
import '../../../../shared/register/register_form_shell.dart';
import '../../../../shared/register/register_search_page.dart';
import '../../../../shared/search/search_criteria_datasource.dart';
import '../../../../shared/search/search_criterion.dart';
import '../../domain/entity/object_provider.dart';
import '../bloc/provider_bloc.dart';
import '../widget/provider_tab.dart';

/// Tela de Fornecedores — interface 'providers' (1 interface = 1 módulo,
/// ARQUITETURA_MODULOS.md). Onda 3 da Entidade Única
/// (prompt_onda3_provider.md): espelho do carrier da Onda 2 — form com
/// 6 abas: 5 COMPARTILHADAS (shared/entity/widgets, incluindo EntityTaxTab
/// — D1) + a específica ProviderTab.
///
/// O bloc guarda o DRAFT do ObjectProvider inteiro; as abas editam fatias
/// via onChanged; salvar = 1 evento com o objeto completo. Prefill
/// by-document na CRIAÇÃO; 409 de papel duplicado oferece abrir o registro
/// existente em edição.
class ProviderPage extends StatefulWidget {
  const ProviderPage({required this.title, super.key});

  /// Nome da interface no menu (trCatalog) — título das duas telas.
  final String title;

  @override
  State<ProviderPage> createState() => _ProviderPageState();
}

class _ProviderPageState extends State<ProviderPage> {
  late final ProviderBloc _bloc;
  late final CountryLookupDatasource _countryLookup;
  late final StateLookupDatasource _stateLookup;
  late final CityLookupDatasource _cityLookup;
  late final EntityByDocumentDatasource _byDocumentLookup;
  late final SearchCriteriaDatasource _searchDatasource;

  /// Critérios da pesquisa avançada servidos pela API (D-BA2). Falha ao
  /// carregar = lista sem o botão (a tela nunca quebra por isso).
  List<SearchCriterion> _searchCriteria = const [];

  /// Acesso ao form montado: ancora o fields[] do servidor no campo da aba
  /// certa (showServerFieldError — Framework de Mensagens, Onda B). Na
  /// lista o currentState é null.
  final _formViewKey = GlobalKey<_ProviderFormViewState>();

  @override
  void initState() {
    super.initState();
    _bloc = Modular.get<ProviderBloc>()..add(const ProviderListRequested(''));
    _countryLookup = Modular.get<CountryLookupDatasource>();
    _stateLookup = Modular.get<StateLookupDatasource>();
    _cityLookup = Modular.get<CityLookupDatasource>();
    _byDocumentLookup = Modular.get<EntityByDocumentDatasource>();
    _searchDatasource = Modular.get<SearchCriteriaDatasource>();
    _loadSearchCriteria();
  }

  Future<void> _loadSearchCriteria() async {
    try {
      final criteria = await _searchDatasource.criteria();
      if (mounted) setState(() => _searchCriteria = criteria);
    } catch (_) {
      // sem critérios = sem botão; o filtro rápido segue funcionando
    }
  }

  Widget _buildSearch(ProviderListState state) =>
      RegisterSearchPage<ProviderListItem>(
        title: 'register.listTitle'.tr(args: [widget.title]),
        items: state.items,
        loading: state.loading,
        // Engrenagem padrão da lista (Framework de Configurações, decisão 11)
        configModuleKey: 'providers',
        avatarBuilder: (p) => '${p.id}',
        rowBuilder: (p) => [
          p.nickTrade ?? p.nameCompany ?? '',
          p.nameCompany ?? '',
          p.active
              ? 'forms.provider.active'.tr()
              : 'forms.provider.inactive'.tr(),
        ],
        // Paginação (D1/D3): metadados do estado montam a barra da fábrica;
        // filtro novo volta à página 1; troca de tamanho recarrega na 1
        // (a persistência da escolha é da fábrica — D4).
        page: state.request.page,
        pageSize: state.request.pageSize,
        total: state.total,
        onPageChanged: (page) =>
            _bloc.add(ProviderListRequested(state.request.filter, page: page)),
        onPageSizeChanged: (size) =>
            _bloc.add(ProviderListRequested(state.request.filter, pageSize: size)),
        filter: state.request.filter,
        onFilterChanged: (filter) => _bloc.add(ProviderListRequested(filter)),
        // Pesquisa avançada (D-BA9): critérios novos voltam à página 1 e
        // somam em E com o filtro rápido corrente (D-BA6).
        searchCriteria: _searchCriteria,
        searchDatasource: _searchDatasource,
        criteriaValues: state.request.criteria,
        onCriteriaChanged: (criteria) => _bloc
            .add(ProviderListRequested(state.request.filter, criteria: criteria)),
        // Ordenação (PAG.E2): a API diz os campos; o bloc aplica e grava.
        sort: state.request.sort,
        sortOptions: state.sortOptions,
        onSortChanged: (sort) => _bloc.add(ProviderSortRequested(sort)),
        onNew: () => _bloc.add(const ProviderNewPressed()),
        onView: (item) => _bloc.add(ProviderEditPressed(item.id)),
      );

  Widget _buildForm(ProviderFormState state) => _ProviderFormView(
        key: _formViewKey,
        title: widget.title,
        draft: state.draft,
        creating: state.creating,
        saving: state.saving,
        countryLookup: _countryLookup,
        stateLookup: _stateLookup,
        cityLookup: _cityLookup,
        byDocumentLookup: _byDocumentLookup,
        onDraftChanged: (draft) => _bloc.add(ProviderDraftChanged(draft)),
        onSave: () => _bloc.add(ProviderSaveRequested(
            draft: state.draft, creating: state.creating)),
        onBack: () => _bloc.add(const ProviderBackToListPressed()),
        onDelete: state.creating || state.draft.id == null
            ? null
            : () => _bloc.add(ProviderDeleteRequested(state.draft.id!)),
      );

  /// 409 de papel duplicado (code DUP_ROLE do catálogo) é uma DECISÃO
  /// tipada via ponte (R4): Sim = abrir o registro existente em edição;
  /// Cancelar (ou fechar) = permanecer no form.
  Future<void> _askDuplicateRole(int existingId) async {
    final decision = await askDecision(
      context,
      message: 'forms.provider.duplicateRole'.tr(),
      yesLabel: 'forms.provider.openEdit'.tr(),
    );
    if (decision == SetesDecision.yes && mounted) {
      _bloc.add(ProviderEditPressed(existingId));
    }
  }

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<ProviderBloc, ProviderBlocState>(
        bloc: _bloc,
        listenWhen: (_, current) =>
            current is ProviderActionSuccess ||
            current is ProviderActionFailure ||
            current is ProviderDuplicateRole,
        // PONTE de feedback (Framework de Mensagens): a tela nunca chama
        // ScaffoldMessenger/AlertDialog — sucesso = SnackBar via ponte (R1);
        // falha = dialog, com fields[] do servidor ancorado no campo (aba
        // certa + foco) quando o form está montado; DUP_ROLE = decisão (R4).
        listener: (context, state) {
          if (state is ProviderDuplicateRole) {
            _askDuplicateRole(state.existingId);
            return;
          }
          if (state is ProviderActionSuccess) {
            showSuccessFeedback(context, state.messageKey);
            return;
          }
          final failure = (state as ProviderActionFailure).failure;
          final form = _formViewKey.currentState;
          if (failure.fields.isNotEmpty && form != null) {
            form.showServerFieldError(failure);
          } else {
            showFailureFeedback(context, failure);
          }
        },
        buildWhen: (_, current) =>
            current is ProviderListState || current is ProviderFormState,
        builder: (context, state) => switch (state) {
          ProviderFormState() => _buildForm(state),
          ProviderListState() => _buildSearch(state),
          _ => _buildSearch(const ProviderListState(loading: true)),
        },
      );
}

/// Form artesanal com SetesFormShell + TabBar/TabBarView (caso de grupos
/// naturais da criar-formulario-cadastro.md, item 2). O estado do form é o
/// DRAFT no bloc — este widget é apresentação: repassa fatias editadas.
///
/// Stateful pelo Framework de Mensagens (Onda B): o TabController próprio
/// permite à mecânica uma-pendência (R3) e ao fields[] do servidor TROCAR
/// para a aba do campo antes do foco (beforeFocus dos PendencyFields).
class _ProviderFormView extends StatefulWidget {
  const _ProviderFormView({
    required this.title,
    required this.draft,
    required this.creating,
    required this.saving,
    required this.countryLookup,
    required this.stateLookup,
    required this.cityLookup,
    required this.byDocumentLookup,
    required this.onDraftChanged,
    required this.onSave,
    required this.onBack,
    required this.onDelete,
    super.key,
  });

  final String title;
  final ObjectProvider draft;
  final bool creating;
  final bool saving;
  final CountryLookupDatasource countryLookup;
  final StateLookupDatasource stateLookup;
  final CityLookupDatasource cityLookup;
  final EntityByDocumentDatasource byDocumentLookup;
  final ValueChanged<ObjectProvider> onDraftChanged;
  final VoidCallback onSave;
  final VoidCallback onBack;
  final VoidCallback? onDelete;

  @override
  State<_ProviderFormView> createState() => _ProviderFormViewState();
}

class _ProviderFormViewState extends State<_ProviderFormView>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 6, vsync: this);

  /// Ganchos de foco/marcação dos campos da aba Principal (R3).
  final _mainHooks = EntityMainTabHooks();

  @override
  void dispose() {
    _tabs.dispose();
    _mainHooks.dispose();
    super.dispose();
  }

  ObjectProvider get _draft => widget.draft;

  /// Validação do draft inteiro (as abas podem estar desmontadas — a fonte
  /// de verdade é o draft do bloc), NA ORDEM das abas e dos campos na tela
  /// (R3). personType 'N' não exige documento. Os names casam com o payload
  /// da API — por eles o fields[] do servidor ancora no campo, trocando
  /// para a aba certa antes do foco.
  List<PendencyField> get _pendencyFields {
    void toMainTab() => _tabs.animateTo(0);
    final isCompany = _draft.personType == 'J';
    return [
      PendencyField(
        name: 'nameCompany',
        beforeFocus: toMainTab,
        focusNode: _mainHooks.nameCompanyFocus,
        fieldKey: _mainHooks.nameCompanyKey,
        validate: () => _draft.nameCompany.trim().isEmpty
            ? 'register.requiredField'.tr(args: [
                (isCompany
                        ? 'forms.entity.nameCompany'
                        : 'forms.entity.nameCompanyPerson')
                    .tr()
              ])
            : null,
      ),
      PendencyField(
        name: 'nickTrade',
        beforeFocus: toMainTab,
        focusNode: _mainHooks.nickTradeFocus,
        fieldKey: _mainHooks.nickTradeKey,
        validate: () => _draft.nickTrade.trim().isEmpty
            ? 'register.requiredField'.tr(args: [
                (isCompany
                        ? 'forms.entity.nickTrade'
                        : 'forms.entity.nickTradePerson')
                    .tr()
              ])
            : null,
      ),
      if (_draft.personType == 'F')
        PendencyField(
          name: 'cpf',
          beforeFocus: toMainTab,
          focusNode: _mainHooks.cpfFocus,
          fieldKey: _mainHooks.cpfKey,
          // D-CJ8: o julgamento ÚNICO do CPF (o mesmo da marca inline — R3)
          validate: () => switch (cpfProblem(_draft.person?.cpf)) {
            FederalIdProblem.missing =>
              'register.requiredField'.tr(args: ['forms.entity.cpf'.tr()]),
            FederalIdProblem.invalid => 'forms.entity.cpfInvalid'.tr(),
            null => null,
          },
        ),
      if (_draft.personType == 'J')
        PendencyField(
          name: 'cnpj',
          beforeFocus: toMainTab,
          focusNode: _mainHooks.cnpjFocus,
          fieldKey: _mainHooks.cnpjKey,
          // D-CJ8 (onda 1 da frente do CNPJ alfanumérico): o julgamento ÚNICO do CNPJ — forma canônica + DV da peça, letras incluídas
          validate: () => switch (cnpjProblem(_draft.company?.cnpj)) {
            FederalIdProblem.missing =>
              'register.requiredField'.tr(args: ['forms.entity.cnpj'.tr()]),
            FederalIdProblem.invalid => 'forms.entity.cnpjInvalid'.tr(),
            null => null,
          },
        ),
    ];
  }

  /// Ancora o fields[] do envelope 400/409 no campo — aba certa + foco
  /// (chamado pelo listener do bloc via GlobalKey).
  Future<void> showServerFieldError(Failure failure) =>
      showServerFieldFeedback(context, failure, _pendencyFields);

  Future<void> _save() async {
    if (!await ensureNoPendency(context, _pendencyFields)) return;
    widget.onSave();
  }

  /// Exclusão confirmada via decisão TIPADA da ponte (R4): Sim = excluir;
  /// Cancelar (ou fechar) = nada. Sem ação alternativa → sem botão Não.
  Future<void> _confirmDelete() async {
    final decision = await askDecision(
      context,
      message: 'register.confirmDelete'.tr(),
      yesLabel: 'register.delete'.tr(),
    );
    if (decision == SetesDecision.yes) widget.onDelete?.call();
  }

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    return RegisterFormShell(
      // D-PV2: o onDelete só chega na EDIÇÃO — registro novo = sem ele (salvar pede INSERIR; editar, ALTERAR)
      creating: widget.onDelete == null,
      title: widget.title,
      saving: widget.saving,
      onBack: widget.onBack,
      onSave: _save,
      onDelete: widget.onDelete != null ? _confirmDelete : null,
      // Troca de registro reinicia abas e controllers (o form fica montado
      // no fluxo DUP_ROLE → abrir em edição).
      child: KeyedSubtree(
        key: ValueKey(
            widget.creating ? 'provider-new' : 'provider-${draft.id}'),
        child: Column(
          children: [
            SetesTabBar(
              controller: _tabs,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                SetesTab(text: 'register.tabMain'.tr()),
                SetesTab(text: 'register.tabAddresses'.tr()),
                SetesTab(text: 'register.tabPhones'.tr()),
                SetesTab(text: 'register.tabSocialMedia'.tr()),
                SetesTab(text: 'forms.provider.tab'.tr()),
                SetesTab(text: 'forms.entityTax.tab'.tr()),
              ],
            ),
            Expanded(
              child: SetesTabBarView(
                controller: _tabs,
                // D-PV32: a cadeia e a aba Tributação congelam quando a entity é o próprio estabelecimento
                children: freezeChainTabs(frozen: draft.ownEstablishment, indexes: const {0, 1, 2, 3, 5}, tabs: [
                  EntityMainTab(
                    value: draft,
                    onChanged: (fiscal) =>
                        widget.onDraftChanged(draft.mergeFiscal(fiscal)),
                    // Prefill by-document só na CRIAÇÃO (decisões 3/9/10)
                    byDocumentLookup: widget.byDocumentLookup,
                    prefillEnabled: widget.creating,
                    hooks: _mainHooks,
                  ),
                  AddressListTab(
                    items: draft.addresses,
                    countryLookup: widget.countryLookup,
                    stateLookup: widget.stateLookup,
                    cityLookup: widget.cityLookup,
                    onChanged: (list) => widget
                        .onDraftChanged(draft.copyWith(addresses: list)),
                  ),
                  PhoneListTab(
                    items: draft.phones,
                    onChanged: (list) =>
                        widget.onDraftChanged(draft.copyWith(phones: list)),
                  ),
                  SocialMediaListTab(
                    items: draft.socialMedia,
                    onChanged: (list) => widget
                        .onDraftChanged(draft.copyWith(socialMedia: list)),
                  ),
                  ProviderTab(
                    value: draft,
                    onChanged: widget.onDraftChanged,
                  ),
                  // Aba Tributação COMPARTILHADA (D1): edita a fatia `tax`
                  // do draft (o form SEMPRE envia — toJson usa default)
                  EntityTaxTab(
                    value: draft.tax ?? const EntityTaxData(),
                    onChanged: (tax) =>
                        widget.onDraftChanged(draft.copyWith(tax: tax)),
                  ),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

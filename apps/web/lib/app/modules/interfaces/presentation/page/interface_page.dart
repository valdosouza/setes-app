import 'package:core/core.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:setes_widgets/setes_widgets.dart';

import '../../../../shared/feedback/feedback.dart';
import '../../../../shared/feedback/form_pendency.dart';
import '../../../../shared/field_config/field_config_loader.dart';
import '../../../../shared/register/field_config_merge.dart';
import '../../../../shared/register/register_form_page.dart';
import '../../../../shared/register/register_search_page.dart';
import '../../../../shared/search/search_criteria_datasource.dart';
import '../../../../shared/search/search_criterion.dart';
import '../../data/datasource/interface_config_catalog_datasource.dart';
import '../../data/datasource/interface_datasource.dart';
import '../../domain/entity/interface_entity.dart';
import '../../domain/entity/privilege_entity.dart';
import '../bloc/interface_bloc.dart';
import '../widget/interface_configs_section.dart';

/// Tela de Interfaces — interface 'interfaces' (1 interface = 1 módulo,
/// ARQUITETURA_MODULOS.md). Pesquisa ↔ formulário orquestrados pelo
/// InterfaceBloc; a página só traduz estados em widgets da fábrica.
/// Acesso: role='super' — sem ACL adicional (decisão 2026-07-09).
///
/// Código da interface gerado pelo backend (MAX+1 — decisão do Valdo
/// 2026-07-11): campo readOnly, vazio na inclusão e preenchido na edição.
/// A tela também gerencia os privilégios da interface
/// (tb_interface_has_privilege) via checkboxes: labels = description da
/// tb_privilege direto do banco (sem tradução); os ids selecionados vivem
/// no ESTADO DA PÁGINA (`Set<int>`), como o padrão de lookup — nunca nos
/// values do onSave da fábrica.
class InterfacePage extends StatefulWidget {
  const InterfacePage({required this.title, super.key});

  /// Nome da interface no menu (trCatalog) — título das duas telas.
  final String title;

  @override
  State<InterfacePage> createState() => _InterfacePageState();
}

class _InterfacePageState extends State<InterfacePage> with FieldConfigLoader {
  late final InterfaceBloc _bloc;
  late final InterfaceDatasource _datasource;
  late final InterfaceConfigCatalogDatasource _configsDatasource;
  late final SearchCriteriaDatasource _searchDatasource;

  /// Critérios da pesquisa avançada servidos pela API (D-BA2). Falha ao
  /// carregar = lista sem o botão (a tela nunca quebra por isso).
  List<SearchCriterion> _searchCriteria = const [];

  /// Acesso ao estado da fábrica: ancora o fields[] do servidor no campo
  /// (showServerFieldError — Framework de Mensagens, Onda B).
  final _formPageKey = GlobalKey<RegisterFormPageState>();

  /// Lista de apoio dos checkboxes (tb_privilege) — carregada uma vez
  /// no initState via datasource (mesmo padrão dos lookups FK).
  List<PrivilegeEntity> _privileges = [];

  /// Privilégios selecionados no formulário — estado da página.
  Set<int> _selectedPrivilegeIds = {};

  /// kind da interface (decisão 13 do Framework de Configurações):
  /// 'T' = tela (vai a menu), 'R' = recurso/aba vendável (nunca vai a menu).
  /// Deixou de ser texto livre — dropdown no estado da página.
  String _kind = 'T';

  /// A marca "tela só da Setes" (setes-app:AUTH.E4.P1): 'S' só da Setes, 'N' do cliente. Na tela nova começa
  /// SEM escolha e salvar sem ela é pendência (SETES-APP#49) — a auth-api a exige na criação e a coluna não
  /// tem DEFAULT (quem cria a tela diz de quem ela é). Na alteração, a que a tela já tem.
  String? _vendorOnly;
  final _vendorOnlyKey = GlobalKey<FormFieldState<String>>();
  final _vendorOnlyFocus = FocusNode();

  @override
  void dispose() {
    _vendorOnlyFocus.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _bloc = Modular.get<InterfaceBloc>()..add(const InterfaceListRequested(''));
    _datasource = Modular.get<InterfaceDatasource>();
    _configsDatasource = Modular.get<InterfaceConfigCatalogDatasource>();
    _searchDatasource = Modular.get<SearchCriteriaDatasource>();
    _loadPrivileges();
    _loadSearchCriteria();
    loadFieldConfig('interfaces'); // engine de campos configuráveis (decisão 7)
  }

  Future<void> _loadSearchCriteria() async {
    try {
      final criteria = await _searchDatasource.criteria();
      if (mounted) setState(() => _searchCriteria = criteria);
    } catch (_) {
      // sem critérios = sem botão; o filtro rápido segue funcionando
    }
  }

  Future<void> _loadPrivileges() async {
    try {
      final privileges = await _datasource.getPrivileges();
      if (mounted) setState(() => _privileges = privileges);
    } on Failure catch (failure) {
      // PONTE de feedback (Framework de Mensagens) — nunca ScaffoldMessenger.
      if (mounted) await showFailureFeedback(context, failure);
    } catch (_) {
      if (mounted) {
        await showFailureFeedback(
            context, const Failure(message: 'register.error'));
      }
    }
  }

  /// D-PV25 (re-gate socrático da costura A1, L4): a config gravada leva o
  /// CONFIGURAR da interface no servidor — a lista da tela acompanha.
  void _markConfigurePair() {
    final configure = _privileges.where((p) => p.description == 'CONFIGURAR');
    if (configure.isEmpty || !mounted) return;
    setState(() => _selectedPrivilegeIds = {
          ..._selectedPrivilegeIds,
          configure.first.id,
        });
  }

  /// D-PV65: a última config excluída levou o CONFIGURAR no servidor.
  void _unmarkConfigurePair() {
    final configure = _privileges.where((p) => p.description == 'CONFIGURAR');
    if (configure.isEmpty || !mounted) return;
    setState(() => _selectedPrivilegeIds = {..._selectedPrivilegeIds}
      ..remove(configure.first.id));
  }

  void _openNew() {
    setState(() {
      _selectedPrivilegeIds = {};
      _kind = 'T';
      _vendorOnly = null;
    });
    _bloc.add(const InterfaceNewPressed());
  }

  void _openEdit(InterfaceEntity entity) {
    setState(() {
      _selectedPrivilegeIds = entity.privilegeIds.toSet();
      _kind = entity.kind == 'R' ? 'R' : 'T';
      _vendorOnly = entity.vendorOnly == 'S' || entity.vendorOnly == 'N' ? entity.vendorOnly : null;
    });
    _bloc.add(InterfaceEditPressed(entity));
  }

  String? _validateRequired(String? value) =>
      (value == null || value.trim().isEmpty) ? 'register.required'.tr() : null;

  String? _nullIfEmpty(String? value) {
    final text = value?.trim() ?? '';
    return text.isEmpty ? null : text;
  }

  /// kind da interface (decisão 13): dropdown Tela × Recurso — 'R' nunca
  /// aparece no menu; a tela pai monta/omite a aba pelo contrato.
  List<Widget> _buildKindSection() => [
        SetesDropdown<String>(
          label: 'forms.interface.kind'.tr(),
          items: const ['T', 'R'],
          value: _kind,
          itemLabel: (kind) => kind == 'R'
              ? 'forms.interface.kindResource'.tr()
              : 'forms.interface.kindScreen'.tr(),
          onChanged: (kind) => setState(() => _kind = kind ?? 'T'),
        ),
        const SizedBox(height: 16),
      ];

  String? _vendorOnlyPendency() => _vendorOnly == null ? 'forms.interface.vendorOnlyRequired' : null;

  /// R3 — a marca fica fora da fábrica (como o Tipo), então a pendência dela é da página: dialog → OK →
  /// marca e foca SÓ ela; a fábrica já validou os campos dela antes de chamar o onSave.
  List<PendencyField> get _pendencyFields => [
        PendencyField(
          name: 'vendorOnly',
          validate: _vendorOnlyPendency,
          focusNode: _vendorOnlyFocus,
          fieldKey: _vendorOnlyKey,
        ),
      ];

  /// A marca "de quem é a tela" (setes-app:AUTH.E4.P1): 'S' Só da Setes × 'N' Do cliente.
  List<Widget> _buildVendorOnlySection() => [
        SetesDropdown<String>(
          fieldKey: _vendorOnlyKey,
          focusNode: _vendorOnlyFocus,
          label: 'forms.interface.vendorOnly'.tr(),
          items: const ['S', 'N'],
          value: _vendorOnly,
          itemLabel: (mark) => mark == 'S'
              ? 'forms.interface.vendorOnlySetes'.tr()
              : 'forms.interface.vendorOnlyCustomer'.tr(),
          validator: (_) => _vendorOnlyPendency()?.tr(),
          onChanged: (mark) => setState(() => _vendorOnly = mark),
        ),
        const SizedBox(height: 16),
      ];

  /// Seção de privilégios renderizada via [RegisterFormPage.extraChildren]:
  /// checkboxes fora do Tab (contrato visual, item 8).
  List<Widget> _buildPrivilegesSection() => [
        SetesText(
          'forms.interface.privileges'.tr(),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        ExcludeFocusTraversal(
          child: Column(
            children: [
              for (final privilege in _privileges)
                SetesCheckbox(
                  label: privilege.description ?? '',
                  value: _selectedPrivilegeIds.contains(privilege.id),
                  onChanged: (checked) => setState(() {
                    if (checked ?? false) {
                      _selectedPrivilegeIds.add(privilege.id);
                    } else {
                      _selectedPrivilegeIds.remove(privilege.id);
                    }
                  }),
                ),
            ],
          ),
        ),
      ];

  Widget _buildForm(InterfaceFormState state) {
    final editing = state.editing;
    final creating = editing == null;
    return RegisterFormPage(
      key: _formPageKey,
      title: widget.title,
      saving: state.saving,
      initialValues: creating
          ? const {}
          : {
              'id':           '${editing.id}',
              'description':  editing.description ?? '',
              'groupDefault': editing.groupDefault ?? '',
              'i18nKey':      editing.i18nKey ?? '',
              'position':     editing.position ?? '',
            },
      fields: applyFieldConfig([
        // Código gerado pelo backend (MAX+1): sempre readOnly — vazio na
        // inclusão, preenchido na edição (decisão do Valdo 2026-07-11).
        RegisterField(
          name:     'id',
          size:     SetesFieldSize.small,
          label:    'forms.interface.code'.tr(),
          readOnly: true,
        ),
        RegisterField(
          name:      'description',
          label:     'forms.interface.description'.tr(),
          validator: _validateRequired,
        ),
        RegisterField(
          name:  'groupDefault',
          size:  SetesFieldSize.medium,
          label: 'forms.interface.group'.tr(),
        ),
        RegisterField(
          name:  'i18nKey',
          size:  SetesFieldSize.medium,
          label: 'forms.interface.i18nKey'.tr(),
        ),
        // position é texto livre (decisão do Valdo 2026-07-11); kind virou
        // dropdown T/R no extraChildren (decisão 13 — Framework de Configs).
        RegisterField(
          name:  'position',
          size:  SetesFieldSize.small,
          label: 'forms.interface.position'.tr(),
        ),
      ], fieldConfig),
      extraChildren: [
        ..._buildKindSection(),
        ..._buildVendorOnlySection(),
        ..._buildPrivilegesSection(),
        const SizedBox(height: 16),
        // Catálogo de configurações da interface (decisões 6 e 7) — CRUD
        // autônomo; na inclusão orienta salvar primeiro.
        InterfaceConfigsSection(
          key: ValueKey('configs-${creating ? 'new' : editing.id}'),
          interfaceId: creating ? null : editing.id,
          datasource: _configsDatasource,
          onConfigSaved: _markConfigurePair,
          onConfigureRetired: _unmarkConfigurePair,
        ),
      ],
      onSave: (values) async {
        if (!await ensureNoPendency(context, _pendencyFields)) return;
        _bloc.add(InterfaceSaveRequested(
          entity: InterfaceEntity(
            id:           creating ? 0 : editing.id, // ignorado no POST
            description:  values['description'] ?? '',
            groupDefault: _nullIfEmpty(values['groupDefault']),
            i18nKey:      _nullIfEmpty(values['i18nKey']),
            kind:         _kind,
            vendorOnly:   _vendorOnly,
            position:     _nullIfEmpty(values['position']),
            privilegeIds: _selectedPrivilegeIds.toList()..sort(),
          ),
          creating: creating,
        ));
      },
      onCancel: () => _bloc.add(const InterfaceBackToListPressed()),
      onDelete: creating
          ? null
          : () => _bloc.add(InterfaceDeleteRequested(editing.id)),
      canDelete: !creating,
        creating: creating,
    );
  }

  Widget _buildSearch(InterfaceListState state) =>
      RegisterSearchPage<InterfaceEntity>(
        title: 'register.listTitle'.tr(args: [widget.title]),
        // Engrenagem padrão da lista (Framework de Configurações, decisão 11)
        configModuleKey: 'interfaces',
        items: state.items,
        loading: state.loading,
        avatarBuilder: (e) => '${e.id}',
        rowBuilder: (e) => [
          e.description ?? '',
          if ((e.groupDefault ?? '').isNotEmpty) e.groupDefault!,
          if ((e.i18nKey ?? '').isNotEmpty) e.i18nKey!,
          // o selo das telas só da Setes (SETES-APP#50); as do cliente ficam como estão
          if (e.vendorOnly == 'S') 'forms.interface.vendorOnlyBadge'.tr(),
        ],
        // Paginação (D1/D3): metadados do estado montam a barra da fábrica;
        // filtro novo volta à página 1; troca de tamanho recarrega na 1
        // (a persistência da escolha é da fábrica — D4).
        page: state.request.page,
        pageSize: state.request.pageSize,
        total: state.total,
        onPageChanged: (page) =>
            _bloc.add(InterfaceListRequested(state.request.filter, page: page)),
        onPageSizeChanged: (size) =>
            _bloc.add(InterfaceListRequested(state.request.filter, pageSize: size)),
        filter: state.request.filter,
        onFilterChanged: (filter) => _bloc.add(InterfaceListRequested(filter)),
        // Pesquisa avançada (D-BA9): critérios novos voltam à página 1 e
        // somam em E com o filtro rápido corrente (D-BA6).
        searchCriteria: _searchCriteria,
        searchDatasource: _searchDatasource,
        criteriaValues: state.request.criteria,
        onCriteriaChanged: (criteria) => _bloc
            .add(InterfaceListRequested(state.request.filter, criteria: criteria)),
        // Ordenação (PAG.E2): a API diz os campos; o bloc aplica e grava.
        sort: state.request.sort,
        sortOptions: state.sortOptions,
        onSortChanged: (sort) => _bloc.add(InterfaceSortRequested(sort)),
        onNew: _openNew,
        onView: _openEdit,
      );

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<InterfaceBloc, InterfaceState>(
        bloc: _bloc,
        listenWhen: (_, current) =>
            current is InterfaceActionSuccess ||
            current is InterfaceActionFailure,
        // PONTE de feedback (Framework de Mensagens): a tela nunca chama
        // ScaffoldMessenger/AlertDialog — sucesso = SnackBar via ponte (R1);
        // falha = dialog, com fields[] do servidor ancorado no campo do
        // formulário quando ele está montado.
        listener: (context, state) {
          if (state is InterfaceActionSuccess) {
            showSuccessFeedback(context, state.messageKey);
            return;
          }
          final failure = (state as InterfaceActionFailure).failure;
          final form = _formPageKey.currentState;
          // A marca fica fora da fábrica: a recusa dela (a guarda da auth-api, `fields: vendorOnly`) vai à
          // ponte da página, que mostra só a mensagem e foca a marca (UX-MSG-02, UX-MSG-04) — a da fábrica
          // não a conhece e mostraria o nome técnico do campo.
          if (failure.fields.isNotEmpty &&
              _pendencyFields.any((f) => matchesServerFieldPath(f.name, failure.fields.first.field))) {
            showServerFieldFeedback(context, failure, _pendencyFields);
          } else if (failure.fields.isNotEmpty && form != null) {
            form.showServerFieldError(failure);
          } else {
            showFailureFeedback(context, failure);
          }
        },
        buildWhen: (_, current) =>
            current is InterfaceListState || current is InterfaceFormState,
        builder: (context, state) => switch (state) {
          InterfaceFormState() => _buildForm(state),
          InterfaceListState() => _buildSearch(state),
          _ => _buildSearch(const InterfaceListState(loading: true)),
        },
      );
}

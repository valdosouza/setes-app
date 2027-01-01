import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:setes_widgets/setes_widgets.dart';

import '../../../../shared/feedback/feedback.dart';
import '../../../../shared/field_config/field_config_loader.dart';
import '../../../../shared/register/field_config_merge.dart';
import '../../../../shared/register/register_form_page.dart';
import '../../../../shared/register/register_search_page.dart';
import '../../../../shared/search/search_criteria_datasource.dart';
import '../../../../shared/search/search_criterion.dart';
import '../../domain/entity/privilege_entity.dart';
import '../bloc/privilege_bloc.dart';

/// Tela de Privilégios — interface 'privileges' (1 interface = 1 módulo,
/// ARQUITETURA_MODULOS.md). Pesquisa ↔ formulário orquestrados pelo
/// PrivilegeBloc; a página só traduz estados em widgets da fábrica.
/// Acesso: role='super' — sem ACL adicional (decisão 2026-07-09).
///
/// Código do privilégio gerado pelo backend (MAX+1 — precedente do cadastro
/// de Interfaces, decisão do Valdo 2026-07-11): campo readOnly, vazio na
/// inclusão e preenchido na edição. As descriptions alimentam os checkboxes
/// da tela de Interfaces (tb_interface_has_privilege) — direto do banco,
/// sem tradução.
class PrivilegePage extends StatefulWidget {
  const PrivilegePage({required this.title, super.key});

  /// Nome da interface no menu (trCatalog) — título das duas telas.
  final String title;

  @override
  State<PrivilegePage> createState() => _PrivilegePageState();
}

class _PrivilegePageState extends State<PrivilegePage> with FieldConfigLoader {
  late final PrivilegeBloc _bloc;
  late final SearchCriteriaDatasource _searchDatasource;

  /// Critérios da pesquisa avançada servidos pela API (D-BA2). Falha ao
  /// carregar = lista sem o botão (a tela nunca quebra por isso).
  List<SearchCriterion> _searchCriteria = const [];

  /// Acesso ao estado da fábrica: ancora o fields[] do servidor no campo
  /// (showServerFieldError — Framework de Mensagens, Onda B).
  final _formPageKey = GlobalKey<RegisterFormPageState>();

  @override
  void initState() {
    super.initState();
    _bloc = Modular.get<PrivilegeBloc>()..add(const PrivilegeListRequested(''));
    _searchDatasource = Modular.get<SearchCriteriaDatasource>();
    _loadSearchCriteria();
    loadFieldConfig('privileges'); // engine de campos configuráveis (decisão 7)
  }

  Future<void> _loadSearchCriteria() async {
    try {
      final criteria = await _searchDatasource.criteria();
      if (mounted) setState(() => _searchCriteria = criteria);
    } catch (_) {
      // sem critérios = sem botão; o filtro rápido segue funcionando
    }
  }

  String? _validateRequired(String? value) =>
      (value == null || value.trim().isEmpty) ? 'register.required'.tr() : null;

  Widget _buildForm(PrivilegeFormState state) {
    final editing = state.editing;
    final creating = editing == null;
    return RegisterFormPage(
      key: _formPageKey,
      title: widget.title,
      saving: state.saving,
      initialValues: creating
          ? const {}
          : {'id': '${editing.id}', 'description': editing.description ?? ''},
      fields: applyFieldConfig([
        // Código gerado pelo backend (MAX+1): sempre readOnly — vazio na
        // inclusão, preenchido na edição (decisão do Valdo 2026-07-11).
        RegisterField(
          name:     'id',
          size:     SetesFieldSize.small,
          label:    'forms.privilege.code'.tr(),
          readOnly: true,
        ),
        RegisterField(
          name:      'description',
          label:     'forms.privilege.description'.tr(),
          validator: _validateRequired,
        ),
      ], fieldConfig),
      onSave: (values) => _bloc.add(PrivilegeSaveRequested(
        privilege: PrivilegeEntity(
          id:          creating ? 0 : editing.id, // ignorado no POST
          description: values['description'] ?? '',
        ),
        creating: creating,
      )),
      onCancel: () => _bloc.add(const PrivilegeBackToListPressed()),
      onDelete: creating
          ? null
          : () => _bloc.add(PrivilegeDeleteRequested(editing.id)),
      canDelete: !creating,
        creating: creating,
    );
  }

  Widget _buildSearch(PrivilegeListState state) =>
      RegisterSearchPage<PrivilegeEntity>(
        title: 'register.listTitle'.tr(args: [widget.title]),
        // Engrenagem padrão da lista (Framework de Configurações, decisão 11)
        configModuleKey: 'privileges',
        items: state.items,
        loading: state.loading,
        avatarBuilder: (p) => '${p.id}',
        rowBuilder: (p) => [p.description ?? ''],
        // Paginação (D1/D3): metadados do estado montam a barra da fábrica;
        // filtro novo volta à página 1; troca de tamanho recarrega na 1
        // (a persistência da escolha é da fábrica — D4).
        page: state.request.page,
        pageSize: state.request.pageSize,
        total: state.total,
        onPageChanged: (page) =>
            _bloc.add(PrivilegeListRequested(state.request.filter, page: page)),
        onPageSizeChanged: (size) =>
            _bloc.add(PrivilegeListRequested(state.request.filter, pageSize: size)),
        filter: state.request.filter,
        onFilterChanged: (filter) => _bloc.add(PrivilegeListRequested(filter)),
        // Pesquisa avançada (D-BA9): critérios novos voltam à página 1 e
        // somam em E com o filtro rápido corrente (D-BA6).
        searchCriteria: _searchCriteria,
        searchDatasource: _searchDatasource,
        criteriaValues: state.request.criteria,
        onCriteriaChanged: (criteria) => _bloc
            .add(PrivilegeListRequested(state.request.filter, criteria: criteria)),
        // Ordenação (PAG.E2): a API diz os campos; o bloc aplica e grava.
        sort: state.request.sort,
        sortOptions: state.sortOptions,
        onSortChanged: (sort) => _bloc.add(PrivilegeSortRequested(sort)),
        onNew: () => _bloc.add(const PrivilegeNewPressed()),
        onView: (p) => _bloc.add(PrivilegeEditPressed(p)),
      );

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<PrivilegeBloc, PrivilegeState>(
        bloc: _bloc,
        listenWhen: (_, current) =>
            current is PrivilegeActionSuccess ||
            current is PrivilegeActionFailure,
        // PONTE de feedback (Framework de Mensagens): a tela nunca chama
        // ScaffoldMessenger/AlertDialog — sucesso = SnackBar via ponte (R1);
        // falha = dialog, com fields[] do servidor ancorado no campo do
        // formulário quando ele está montado.
        listener: (context, state) {
          if (state is PrivilegeActionSuccess) {
            showSuccessFeedback(context, state.messageKey);
            return;
          }
          final failure = (state as PrivilegeActionFailure).failure;
          final form = _formPageKey.currentState;
          if (failure.fields.isNotEmpty && form != null) {
            form.showServerFieldError(failure);
          } else {
            showFailureFeedback(context, failure);
          }
        },
        buildWhen: (_, current) =>
            current is PrivilegeListState || current is PrivilegeFormState,
        builder: (context, state) => switch (state) {
          PrivilegeFormState() => _buildForm(state),
          PrivilegeListState() => _buildSearch(state),
          _ => _buildSearch(const PrivilegeListState(loading: true)),
        },
      );
}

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
import '../../domain/entity/country_entity.dart';
import '../bloc/country_bloc.dart';

/// Tela de Países — interface 'countries' (1 interface = 1 módulo,
/// ARQUITETURA_MODULOS.md). Pesquisa ↔ formulário orquestrados pelo
/// CountryBloc; a página só traduz estados em widgets da fábrica.
/// Acesso: role='super' — sem ACL adicional (decisão 2026-07-09).
///
/// Código do país = padrão mundial BACEN (Brasil 1058), informado na
/// inclusão e imutável na edição (decisão do Valdo 2026-07-10).
class CountryPage extends StatefulWidget {
  const CountryPage({required this.title, super.key});

  /// Nome da interface no menu (trCatalog) — título das duas telas.
  final String title;

  @override
  State<CountryPage> createState() => _CountryPageState();
}

class _CountryPageState extends State<CountryPage> with FieldConfigLoader {
  late final CountryBloc _bloc;
  late final SearchCriteriaDatasource _searchDatasource;

  /// Critérios da pesquisa avançada servidos pela API (D-BA2). Falha ao
  /// carregar = lista sem o botão (a tela nunca quebra por isso).
  List<SearchCriterion> _searchCriteria = const [];

  /// Acesso ao estado da fábrica: ancora o fields[] do servidor no campo
  /// (showServerFieldError — Framework de Mensagens, piloto Onda A).
  final _formPageKey = GlobalKey<RegisterFormPageState>();

  @override
  void initState() {
    super.initState();
    _bloc = Modular.get<CountryBloc>()..add(const CountryListRequested(''));
    _searchDatasource = Modular.get<SearchCriteriaDatasource>();
    _loadSearchCriteria();
    loadFieldConfig('countries'); // engine de campos configuráveis (decisão 7)
  }

  Future<void> _loadSearchCriteria() async {
    try {
      final criteria = await _searchDatasource.criteria();
      if (mounted) setState(() => _searchCriteria = criteria);
    } catch (_) {
      // sem critérios = sem botão; o filtro rápido segue funcionando
    }
  }

  String? _validateCode(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'register.required'.tr();
    final code = int.tryParse(text);
    if (code == null || code <= 0) return 'register.invalidNumber'.tr();
    return null;
  }

  String? _validateRequired(String? value) =>
      (value == null || value.trim().isEmpty) ? 'register.required'.tr() : null;

  Widget _buildForm(CountryFormState state) {
    final editing = state.editing;
    final creating = editing == null;
    return RegisterFormPage(
      key: _formPageKey,
      title: widget.title,
      saving: state.saving,
      initialValues: creating
          ? const {}
          : {'id': '${editing.id}', 'name': editing.name ?? ''},
      fields: applyFieldConfig([
        RegisterField(
          name:         'id',
          size:         SetesFieldSize.small,
          label:        'forms.country.code'.tr(),
          keyboardType: TextInputType.number,
          readOnly:     !creating, // código BACEN imutável na edição
          validator:    creating ? _validateCode : null,
        ),
        RegisterField(
          name:      'name',
          label:     'forms.country.name'.tr(),
          validator: _validateRequired,
        ),
      ], fieldConfig),
      onSave: (values) => _bloc.add(CountrySaveRequested(
        country: CountryEntity(
          id:   int.parse(values['id']!),
          name: values['name'] ?? '',
        ),
        creating: creating,
      )),
      onCancel: () => _bloc.add(const CountryBackToListPressed()),
      onDelete: creating
          ? null
          : () => _bloc.add(CountryDeleteRequested(editing.id)),
      canDelete: !creating,
        creating: creating,
    );
  }

  Widget _buildSearch(CountryListState state) => RegisterSearchPage<CountryEntity>(
        title: 'register.listTitle'.tr(args: [widget.title]),
        // Engrenagem padrão da lista (Framework de Configurações, decisão 11)
        configModuleKey: 'countries',
        items: state.items,
        loading: state.loading,
        avatarBuilder: (c) => '${c.id}',
        rowBuilder: (c) => [c.name ?? ''],
        // Paginação (D1/D3): metadados do estado montam a barra da fábrica;
        // filtro novo volta à página 1; troca de tamanho recarrega na 1
        // (a persistência da escolha é da fábrica — D4).
        page: state.request.page,
        pageSize: state.request.pageSize,
        total: state.total,
        onPageChanged: (page) =>
            _bloc.add(CountryListRequested(state.request.filter, page: page)),
        onPageSizeChanged: (size) =>
            _bloc.add(CountryListRequested(state.request.filter, pageSize: size)),
        filter: state.request.filter,
        onFilterChanged: (filter) => _bloc.add(CountryListRequested(filter)),
        // Pesquisa avançada (D-BA9): critérios novos voltam à página 1 e
        // somam em E com o filtro rápido corrente (D-BA6).
        searchCriteria: _searchCriteria,
        searchDatasource: _searchDatasource,
        criteriaValues: state.request.criteria,
        onCriteriaChanged: (criteria) =>
            _bloc.add(CountryListRequested(state.request.filter, criteria: criteria)),
        // Ordenação (PAG.E2): a API diz os campos; o bloc aplica e grava.
        sort: state.request.sort,
        sortOptions: state.sortOptions,
        onSortChanged: (sort) => _bloc.add(CountrySortRequested(sort)),
        onNew: () => _bloc.add(const CountryNewPressed()),
        onView: (c) => _bloc.add(CountryEditPressed(c)),
      );

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<CountryBloc, CountryState>(
        bloc: _bloc,
        listenWhen: (_, current) =>
            current is CountryActionSuccess || current is CountryActionFailure,
        // PONTE de feedback (Framework de Mensagens): a tela nunca chama
        // ScaffoldMessenger/AlertDialog — sucesso = SnackBar via ponte (R1);
        // falha = dialog, com fields[] do servidor ancorado no campo do
        // formulário quando ele está montado.
        listener: (context, state) {
          if (state is CountryActionSuccess) {
            showSuccessFeedback(context, state.messageKey);
            return;
          }
          final failure = (state as CountryActionFailure).failure;
          final form = _formPageKey.currentState;
          if (failure.fields.isNotEmpty && form != null) {
            form.showServerFieldError(failure);
          } else {
            showFailureFeedback(context, failure);
          }
        },
        buildWhen: (_, current) =>
            current is CountryListState || current is CountryFormState,
        builder: (context, state) => switch (state) {
          CountryFormState() => _buildForm(state),
          CountryListState() => _buildSearch(state),
          _ => _buildSearch(const CountryListState(loading: true)),
        },
      );
}

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:setes_validators/setes_validators.dart';
import 'package:setes_widgets/setes_widgets.dart';

import '../../../../shared/feedback/feedback.dart';
import '../../../../shared/field_config/field_config_loader.dart';
import '../../../../shared/register/field_config_merge.dart';
import '../../../../shared/register/register_form_page.dart';
import '../../../../shared/register/register_search_page.dart';
import '../../../../shared/search/search_criteria_datasource.dart';
import '../../../../shared/search/search_criterion.dart';
import '../../domain/entity/terminal_entity.dart';
import '../bloc/terminal_bloc.dart';
import '../widget/terminal_details_section.dart';
import '../widget/terminal_extras_state.dart';

/// Tela de Terminais — interface 'terminals' (1 interface = 1 módulo,
/// ARQUITETURA_MODULOS.md; frente tb_terminal, onda 0). Pesquisa ↔
/// formulário orquestrados pelo TerminalBloc; a página só traduz estados em
/// widgets da fábrica. Acesso: admin do estabelecimento (D-TM14).
///
/// Número do terminal gerado pelo backend (MAX+1 contando excluídos — A-TM4:
/// campo readOnly, vazio na inclusão e preenchido na edição); tipo L/P e
/// ativo na seção [TerminalDetailsSection]; pareamento só leitura (D-TM11).
/// A web é sempre o terminal 0 ("Internet") e não aparece na lista (D-TM16).
class TerminalPage extends StatefulWidget {
  const TerminalPage({required this.title, super.key});

  /// Nome da interface no menu (trCatalog) — título das duas telas.
  final String title;

  @override
  State<TerminalPage> createState() => _TerminalPageState();
}

class _TerminalPageState extends State<TerminalPage> with FieldConfigLoader {
  late final TerminalBloc _bloc;
  late final SearchCriteriaDatasource _searchDatasource;

  /// Critérios da pesquisa avançada servidos pela API (D-BA2).
  List<SearchCriterion> _searchCriteria = const [];

  /// Ancora o fields[] do servidor no campo (Framework de Mensagens, Onda B).
  final _formPageKey = GlobalKey<RegisterFormPageState>();

  /// Estado dos extraChildren (fora dos values da fábrica): tipo e ativo —
  /// sincronizados a cada ABERTURA do formulário (novo/edição); a falha de
  /// salvar preserva a escolha (regra em [TerminalExtrasState]).
  final _extras = TerminalExtrasState();

  /// Campos que a fábrica ancora (RegisterField); 409 em outro campo
  /// (kind/active/id — a seção) vai à ponte como mensagem PRINCIPAL, nunca
  /// como "nome técnico do campo + frase do campo".
  static const _anchorableFields = {'description'};

  @override
  void initState() {
    super.initState();
    _bloc = Modular.get<TerminalBloc>()..add(const TerminalListRequested(''));
    _searchDatasource = Modular.get<SearchCriteriaDatasource>();
    _loadSearchCriteria();
    loadFieldConfig('terminals'); // engine de campos configuráveis (decisão 7)
  }

  Future<void> _loadSearchCriteria() async {
    try {
      final criteria = await _searchDatasource.criteria();
      if (mounted) setState(() => _searchCriteria = criteria);
    } catch (_) {
      // sem critérios = sem botão; o filtro rápido segue funcionando
    }
  }

  Widget _buildForm(TerminalFormState state) {
    final editing = state.editing;
    final creating = editing == null;
    return RegisterFormPage(
      key: _formPageKey,
      title: widget.title,
      saving: state.saving,
      initialValues: creating
          ? const {}
          : {
              'id':          '${editing.id}',
              'description': editing.description,
            },
      fields: applyFieldConfig([
        // Número cunhado pelo backend (MAX+1): sempre readOnly — vazio na
        // inclusão, preenchido na edição (precedente banks/privileges).
        RegisterField(
          name:     'id',
          size:     SetesFieldSize.small,
          label:    'forms.terminal.code'.tr(),
          readOnly: true,
        ),
        RegisterField(
          name:  'description',
          label: 'forms.terminal.description'.tr(),
          validator: SetesValidators.compose([
            SetesValidators.required(),
            SetesValidators.maxLength(50),
          ]),
        ),
      ], fieldConfig),
      extraChildren: [
        TerminalDetailsSection(
          kind: _extras.kind,
          active: _extras.active,
          paired: editing?.paired ?? false,
          pairedAtLabel: editing?.pairedAtLabel,
          onKindChanged: (kind) => setState(() => _extras.kind = kind),
          onActiveChanged: (active) => setState(() => _extras.active = active),
        ),
      ],
      onSave: (values) => _bloc.add(TerminalSaveRequested(
        terminal: TerminalEntity(
          id:          creating ? 0 : editing.id, // ignorado no POST
          description: values['description'] ?? '',
          kind:        _extras.kind,
          active:      _extras.active,
          paired:      editing?.paired ?? false,
          pairedAt:    editing?.pairedAt,
        ),
        creating: creating,
      )),
      onCancel: () => _bloc.add(const TerminalBackToListPressed()),
      onDelete: creating
          ? null
          : () => _bloc.add(TerminalDeleteRequested(editing.id)),
      canDelete: !creating && !(editing.paired),
    );
  }

  Widget _buildSearch(TerminalListState state) =>
      RegisterSearchPage<TerminalEntity>(
        title: 'register.listTitle'.tr(args: [widget.title]),
        // Engrenagem padrão da lista (Framework de Configurações, decisão 11)
        configModuleKey: 'terminals',
        items: state.items,
        loading: state.loading,
        // A web é o terminal 0 — constante, fora da lista (D-TM16)
        banner: Row(children: [
          const Icon(Icons.public, size: 16),
          const SizedBox(width: 8),
          Expanded(child: SetesText('forms.terminal.webBanner'.tr())),
        ]),
        avatarBuilder: (t) => '${t.id}',
        rowBuilder: (t) => [
          t.description,
          TerminalKind.labelKey(t.kind).tr(),
          t.paired
              ? 'forms.terminal.paired'.tr()
              : 'forms.terminal.notPaired'.tr(),
          if (!t.active) 'forms.terminal.inactive'.tr(),
        ],
        page: state.page,
        pageSize: state.pageSize,
        total: state.total,
        onPageChanged: (page) =>
            _bloc.add(TerminalListRequested(state.filter, page: page)),
        onPageSizeChanged: (size) =>
            _bloc.add(TerminalListRequested(state.filter, pageSize: size)),
        filter: state.filter,
        onFilterChanged: (filter) => _bloc.add(TerminalListRequested(filter)),
        searchCriteria: _searchCriteria,
        searchDatasource: _searchDatasource,
        criteriaValues: state.criteria,
        onCriteriaChanged: (criteria) =>
            _bloc.add(TerminalListRequested(state.filter, criteria: criteria)),
        onNew: () => _bloc.add(const TerminalNewPressed()),
        onView: (t) => _bloc.add(TerminalEditPressed(t)),
      );

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<TerminalBloc, TerminalState>(
        bloc: _bloc,
        listenWhen: (_, current) => true,
        // PONTE de feedback (Framework de Mensagens): sucesso = SnackBar via
        // ponte (R1); falha = dialog, com fields[] do servidor ancorado no
        // campo quando o form está montado E o campo é da fábrica (409 de
        // descrição repetida); 409 de kind/active/id (a seção) = dialog com a
        // mensagem PRINCIPAL (os três motivos do TERMINAL_KIND_NOT_ALLOWED
        // chegam inteiros, sem nome técnico de campo na tela).
        listener: (context, state) {
          if (state is TerminalListState) {
            _extras.onList();
            return;
          }
          if (state is TerminalFormState) {
            _extras.onForm(editing: state.editing, saving: state.saving);
            return;
          }
          if (state is TerminalActionSuccess) {
            showSuccessFeedback(context, state.messageKey);
            return;
          }
          final failure = (state as TerminalActionFailure).failure;
          final form = _formPageKey.currentState;
          if (form != null) _extras.onFailureWithFormOpen();
          if (failure.fields.isNotEmpty && form != null &&
              _anchorableFields.contains(failure.fields.first.field)) {
            form.showServerFieldError(failure);
          } else {
            showFailureFeedback(context, failure);
          }
        },
        buildWhen: (_, current) =>
            current is TerminalListState || current is TerminalFormState,
        builder: (context, state) => switch (state) {
          TerminalFormState() => _buildForm(state),
          TerminalListState() => _buildSearch(state),
          _ => _buildSearch(const TerminalListState(loading: true)),
        },
      );
}

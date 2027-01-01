import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:setes_widgets/setes_widgets.dart';

import '../../../../shared/entity/widgets/entity_date.dart';
import '../../../../shared/feedback/feedback.dart';
import '../../../../shared/format/money.dart';
import '../../../../shared/register/list_filter_bar.dart';
import '../../../../shared/register/register_config_button.dart';
import '../../../../shared/register/register_paging_bar.dart';
import '../../../../shared/search/advanced_search_panel.dart';
import '../../../../shared/search/search_criteria_chips.dart';
import '../../../../shared/search/search_criteria_datasource.dart';
import '../../../../shared/search/search_criterion.dart';
import '../../../../shared/web/open_data_url.dart';
import '../../data/datasource/bank_slip_lookup_datasource.dart';
import '../../domain/entity/bank_slip_entity.dart';
import '../bloc/bank_slip_bloc.dart';
import 'bank_slip_detail_view.dart';
import 'bank_slip_format.dart';
import 'bank_slip_issue_dialog.dart';
import '../../../../shared/session/current_interface.dart';

/// Tela de Boletos — interface 'bank-slips', grupo Financeiro
/// (prompt_boleto_emitido.md D1–D11). TELA DE PROCESSO: LISTA em abas por
/// estado DERIVADO (Abertos × Liquidados × Cancelados — `?status=`),
/// filtro por nosso número/documento, paginação e FAB "Emitir boleto"
/// (dialog carteira + títulos + vencimento); tap na linha abre o DETALHE
/// dirigido pelo estado (baixar/cancelar/estornar — cada ação chama a API
/// e recarrega o detalhe).
class BankSlipPage extends StatefulWidget {
  const BankSlipPage({required this.title, super.key});

  /// Nome da interface no menu (trCatalog) — título das telas.
  final String title;

  @override
  State<BankSlipPage> createState() => _BankSlipPageState();
}

class _BankSlipPageState extends State<BankSlipPage>
    with SingleTickerProviderStateMixin {
  late final BankSlipBloc _bloc;
  late final BankSlipLookupDatasource _lookup;
  late final TabController _tabs;
  final _filter = TextEditingController();

  static const _statuses = [
    BankSlipStatus.open,
    BankSlipStatus.settled,
    BankSlipStatus.cancelled,
  ];

  /// Aba refletida na tela — evita reload redundante quando o bloc muda a
  /// aba sozinho (ex.: pós-emissão volta em Abertos).
  String _status = BankSlipStatus.open;

  /// Pesquisa avançada (D-BA9/D-BA10 — molde service_orders): critérios
  /// servidos pela API; falha ao carregar = sem botão (a tela nunca quebra).
  late final SearchCriteriaDatasource _searchDatasource;
  List<SearchCriterion> _searchCriteria = const [];


  @override
  void initState() {
    super.initState();
    // Onda 2 (D-I9): ao abrir a tela, consulta ativa THROTTLED das apresentações
    // vivas (o webhook só liga na Onda 4) — silenciosa; o evento recarrega a lista.
    _bloc = Modular.get<BankSlipBloc>()
      ..add(const BankSlipListRequested(status: BankSlipStatus.open, filter: ''));
    // D-PV40: perguntar ao banco sem mudar estado nele = CONSULTAR (transmitir e consultar são verbos independentes)
    if (CurrentInterface.can('CONSULTAR')) {
      _bloc.add(const BankSlipBankSyncRequested());
    }
    _lookup = Modular.get<BankSlipLookupDatasource>();
    _searchDatasource = Modular.get<SearchCriteriaDatasource>();
    _loadSearchCriteria();
    _tabs = TabController(length: _statuses.length, vsync: this);
    _tabs.addListener(() {
      if (_tabs.indexIsChanging) return;
      final status = _statuses[_tabs.index];
      if (status != _status) {
        _status = status;
        _bloc.add(BankSlipListRequested(status: status));
      }
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    _filter.dispose();
    super.dispose();
  }

  void _search() =>
      _bloc.add(BankSlipListRequested(filter: _filter.text.trim()));

  /// FAB "Emitir boleto": dialog → POST (os 409 de negócio viram dialog
  /// de validação com a mensagem da API, via one-shot + ponte).
  Future<void> _openIssueDialog() async {
    final input = await showBankSlipIssueDialog(context, _lookup);
    if (input != null) _bloc.add(BankSlipIssueRequested(input));
  }

  // -------------------------------------------------------------------
  // Lista (abas por estado derivado)
  // -------------------------------------------------------------------

  Future<void> _loadSearchCriteria() async {
    try {
      final criteria = await _searchDatasource.criteria();
      if (mounted) setState(() => _searchCriteria = criteria);
    } catch (_) {
      // sem critérios = sem botão; o filtro rápido segue funcionando
    }
  }

  /// Critério novo volta à página 1 (default do evento); aba e "só
  /// pendências" são mantidos.
  void _applyCriteria(SearchCriteriaValues criteria) =>
      _bloc.add(BankSlipListRequested(criteria: criteria));

  Future<void> _openAdvancedSearch(SearchCriteriaValues current) async {
    final values = await showAdvancedSearch(
      context: context,
      criteria: _searchCriteria,
      current: current,
      datasource: _searchDatasource,
    );
    if (values != null) _applyCriteria(values);
  }

  /// [widest] = o maior código da página, para a coluna do [SetesRowCode].
  Widget _buildRow(BankSlipListRow slip, String todayIso, String widest) {
    final theme = Theme.of(context);
    final overdue = slip.isOpen &&
        slip.dtExpiration != null &&
        slip.dtExpiration!.isNotEmpty &&
        slip.dtExpiration!.compareTo(todayIso) < 0;
    final cells = [
      'forms.bankSlip.ourNumberRow'.tr(args: [slip.ourNumber]),
      'forms.bankSlip.expirationRow'
          .tr(args: [isoDateToDisplay(slip.dtExpiration)]),
      'forms.bankSlip.valueRow'.tr(args: [setesMoney(slip.value)]),
      'forms.bankSlip.titlesCountRow'.tr(args: ['${slip.titles}']),
      if (overdue) 'forms.bankSlip.overdue'.tr(),
      // D-I28: o banco disse (R/C/V) e o efeito foi recusado aqui — o
      // operador descobre na LISTA, sem abrir boleto por boleto.
      if (slip.hasPendingBankEffects)
        'forms.bankSlip.bankPendingBadge'.tr(args: ['${slip.pendingBankEffects}']),
    ];
    final highlight = overdue || slip.hasPendingBankEffects;
    return SetesListTile(
      leading: SetesRowCode('${slip.id}', widest: widest),
      title: SetesText(slip.customerName ?? ''),
      subtitle: SetesText(
        cells.join(' · '),
        // Vencido em aberto ou voz do banco pendente: cor de erro do tema.
        style: highlight ? TextStyle(color: theme.colorScheme.error) : null,
      ),
      onTap: () => _bloc.add(BankSlipViewRequested(slip.id)),
    );
  }

  Widget _buildListBody(BankSlipListState state) {
    if (state.loading) return const SetesCircularProgressIndicator();
    if (state.items.isEmpty) {
      return Center(child: SetesText('register.emptyList'.tr()));
    }
    final todayIso = bankSlipTodayIso();
    final widest =
        SetesRowCode.widestOf(state.items.map((slip) => '${slip.id}'));
    return ListView.separated(
      itemCount: state.items.length,
      separatorBuilder: (_, __) => const SetesDivider(height: 1),
      itemBuilder: (context, index) =>
          _buildRow(state.items[index], todayIso, widest),
    );
  }

  Widget _buildList(BankSlipListState state) {
    _status = state.status;
    final tabIndex = _statuses.indexOf(state.status);
    if (tabIndex >= 0 && _tabs.index != tabIndex) _tabs.index = tabIndex;

    return SetesScaffold(
      appBar: SetesAppBar(
        automaticallyImplyLeading: false,
        title: SetesText('register.listTitle'.tr(args: [widget.title])),
        actions: [
          // Onda 2: "Atualizar com o banco" — consulta ativa com resumo
          // D-PV40: consultar o banco = CONSULTAR (simétrico ao fisco)
          if (CurrentInterface.can('CONSULTAR'))
          SetesIconButton(
            icon: Icons.sync,
            tooltip: 'forms.bankSlip.bankSync'.tr(),
            onPressed: () => _bloc.add(const BankSlipBankSyncRequested(announce: true)),
          ),
          if (_searchCriteria.isNotEmpty)
            SetesIconButton(
              tooltip: 'search.title'.tr(),
              onPressed: () => _openAdvancedSearch(state.request.criteria),
              icon: Icons.manage_search,
              badgeLabel: '${state.request.criteria.values.length}',
              badgeVisible: !state.request.criteria.isEmpty,
            ),
          const RegisterConfigButton(moduleKey: 'bank-slips'),
        ],
      ),
      // FAB = Emitir boleto (padrão Icons.add da tela de pesquisa)
      // D-PV2: abrir um registro novo = INSERIR na tela atual
      floatingActionButton: !CurrentInterface.can('INSERIR')
          ? null
          : SetesFloatingActionButton(
        tooltip: 'forms.bankSlip.issue'.tr(),
        onPressed: _openIssueDialog,
        icon: Icons.add,
      ),
      body: Column(
        children: [
          // Abas no CORPO (padrão service_orders/settlements — no bottom
          // da AppBar as cores do tema somem no fundo primário).
          SetesTabBar(
            controller: _tabs,
            tabs: [
              SetesTab(text: 'forms.bankSlip.tabOpen'.tr()),
              SetesTab(text: 'forms.bankSlip.tabSettled'.tr()),
              SetesTab(text: 'forms.bankSlip.tabCancelled'.tr()),
            ],
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Ordenação (PAG.E2): a mesma em todas as abas
                  ListFilterBar(
                    sort: state.request.sort,
                    sortOptions: state.sortOptions,
                    onSortChanged: (sort) =>
                        _bloc.add(BankSlipSortRequested(sort)),
                    filter: SetesTextField(
                      label: 'forms.bankSlip.filter'.tr(),
                      hint: 'register.filterHint'.tr(),
                      controller: _filter,
                      suffixIcon: Icons.search,
                      onSuffixPressed: _search,
                      onSubmitted: (_) => _search(),
                    ),
                  ),
                  if (!state.request.criteria.isEmpty) ...[
                    const SizedBox(height: 8),
                    SearchCriteriaChips(
                      criteria: _searchCriteria,
                      values: state.request.criteria,
                      onChanged: _applyCriteria,
                    ),
                  ],
                  // D-I28: filtro "só pendências do banco" (o estado do bloc
                  // é a fonte — a volta do detalhe preserva a escolha).
                  SetesCheckbox(
                    label: 'forms.bankSlip.pendingOnly'.tr(),
                    value: state.pendingOnly,
                    onChanged: (checked) => _bloc.add(
                        BankSlipListRequested(pendingOnly: checked ?? false)),
                  ),
                  const SizedBox(height: 8),
                  Expanded(child: _buildListBody(state)),
                  // Barra de paginação compartilhada no rodapé — só com
                  // os metadados da API no estado.
                  if (state.request.pageSize != null && state.total != null) ...[
                    const SetesDivider(height: 1),
                    const SizedBox(height: 4),
                    RegisterPagingBar(
                      page: state.request.page,
                      pageSize: state.request.pageSize!,
                      total: state.total!,
                      configModuleKey: 'bank-slips',
                      onPageChanged: (page) =>
                          _bloc.add(BankSlipListRequested(page: page)),
                      onPageSizeChanged: (size) =>
                          _bloc.add(BankSlipListRequested(pageSize: size)),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------
  // Detalhe
  // -------------------------------------------------------------------

  Widget _buildDetail(BankSlipDetailState state) => BankSlipDetailView(
        key: ValueKey('bank-slip-${state.slip.id}'),
        title: widget.title,
        slip: state.slip,
        saving: state.saving,
        onBack: () => _bloc.add(const BankSlipBackToListPressed()),
        onSettle: (paidValue, dtPayment) => _bloc.add(BankSlipSettleRequested(
            slip: state.slip, paidValue: paidValue, dtPayment: dtPayment)),
        onCancel: (note) =>
            _bloc.add(BankSlipCancelRequested(slip: state.slip, note: note)),
        onReverse: (reason) => _bloc
            .add(BankSlipReverseRequested(slip: state.slip, reason: reason)),
        onRegister: () => _bloc.add(BankSlipRegisterRequested(state.slip)),
        onRefresh: () => _bloc.add(BankSlipRefreshRequested(state.slip)),
        onPdf: () => _bloc.add(BankSlipPdfRequested(state.slip)),
        onReapply: (e) => _bloc.add(BankSlipReapplyRequested(state.slip, e)),
      );

  /// PDF oficial do banco → nova aba (Flutter Web). Sem navegador, avisa.
  Future<void> _openPdf(String base64) async {
    if (base64.isEmpty || !await openBase64InNewTab(base64)) {
      if (mounted) {
        showValidationFeedback(context, 'forms.bankSlip.pdfUnavailable'.tr());
      }
    }
  }

  Widget _buildDetailLoading() => SetesScaffold(
        appBar: SetesAppBar(
          leading: SetesIconButton(
            icon: Icons.arrow_back_ios_rounded,
            onPressed: () => _bloc.add(const BankSlipBackToListPressed()),
          ),
          title: SetesText(widget.title),
        ),
        body: const SetesCircularProgressIndicator(),
      );

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<BankSlipBloc, BankSlipState>(
        bloc: _bloc,
        listenWhen: (_, current) =>
            current is BankSlipActionSuccess ||
            current is BankSlipActionFailure ||
            current is BankSlipPdfReady,
        // PONTE de feedback (Framework de Mensagens): a tela nunca chama
        // ScaffoldMessenger/AlertDialog para desfecho — sucesso = SnackBar
        // via ponte (R1); falha = dialog (os 409 de negócio — título já
        // com boleto, clientes misturados, boleto fora do estado — viram
        // validação com a mensagem da API); 400 com fields[] ancora pelo
        // name do payload (dtExpiration/agreementId/titles — o dialog de
        // emissão já fechou, sem campo montado para focar).
        listener: (context, state) {
          if (state is BankSlipPdfReady) {
            _openPdf(state.pdfBase64);
            return;
          }
          if (state is BankSlipActionSuccess) {
            showSuccessFeedback(context, state.messageKey,
                args: state.args.isEmpty ? null : state.args);
            return;
          }
          final failure = (state as BankSlipActionFailure).failure;
          if (failure.fields.isNotEmpty &&
              !isSearchCriteriaFailure(failure)) {
            showBankSlipServerFieldFeedback(context, failure);
          } else {
            showFailureFeedback(context, failure);
          }
        },
        buildWhen: (_, current) =>
            current is BankSlipListState ||
            current is BankSlipDetailState ||
            current is BankSlipDetailLoadingState,
        builder: (context, state) => switch (state) {
          BankSlipDetailState() => _buildDetail(state),
          BankSlipDetailLoadingState() => _buildDetailLoading(),
          BankSlipListState() => _buildList(state),
          _ => _buildList(const BankSlipListState(loading: true)),
        },
      );
}

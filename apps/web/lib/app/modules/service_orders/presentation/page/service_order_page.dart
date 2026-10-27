import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:setes_widgets/setes_widgets.dart';

import '../../../../shared/entity/widgets/entity_date.dart';
import '../../../../shared/feedback/feedback.dart';
import '../../../../shared/feedback/form_pendency.dart' show unanchoredFieldsText;
import '../../../../shared/format/money.dart';
import '../../../../shared/ibscbs/ibscbs.dart';
import '../../../../shared/register/register_config_button.dart';
import '../../../../shared/register/register_paging_bar.dart';
import '../../../../shared/search/advanced_search_panel.dart';
import '../../../../shared/search/search_criteria_chips.dart';
import '../../../../shared/search/search_criteria_datasource.dart';
import '../../../../shared/search/search_criterion.dart';
import '../../../../shared/web/open_data_url.dart';
import '../../data/datasource/service_order_datasource.dart';
import '../../domain/entity/service_order_entity.dart';
import '../../domain/entity/service_order_fiscal_entity.dart';
import '../../../../shared/billing/cancel_invoice_dialog.dart';
import '../../../../shared/session/current_interface.dart';
import '../bloc/service_order_bloc.dart';
import 'service_order_fiscal_format.dart';
import 'service_order_keep_invoice_dialog.dart';
import '../widget/service_order_fiscal_section.dart';

/// Tela de Ordens de Serviço — interface 'service-orders', grupo Serviços
/// (Módulo Software House, Onda 4). 1ª TELA DE PROCESSO do produto — FOGE
/// do molde lista+form: LISTA em abas Abertas × Faturadas (consulta por
/// status na API) com Rotina Mensal na AppBar e FAB "Abrir OS" (lookup de
/// cliente); tap na linha abre o DETALHE da OS — aberta permite itens
/// (incluir/editar/remover — o totalizer recalcula no servidor), cancelar
/// e GERAR FATURAMENTO (forma de pagamento + parcelas + vencimento
/// decidido pelo usuário — DP1); faturada é somente leitura.
class ServiceOrderPage extends StatefulWidget {
  const ServiceOrderPage({required this.title, super.key});

  /// Nome da interface no menu (trCatalog) — título das telas.
  final String title;

  @override
  State<ServiceOrderPage> createState() => _ServiceOrderPageState();
}

class _ServiceOrderPageState extends State<ServiceOrderPage>
    with SingleTickerProviderStateMixin {
  late final ServiceOrderBloc _bloc;
  late final ServiceOrderDatasource _datasource;
  late final TabController _tabs;
  final _filter = TextEditingController();

  static const _statuses = ['A', 'F'];

  /// Ordens MARCADAS para o lote (D6: o operador seleciona — segurar um
  /// cliente em negociação tem que ser possível). Vive só na aba Abertas e é
  /// limpa quando a lista MUDA (aba, página, tamanho de página ou filtro):
  /// marcar 12 na página 1, filtrar por outro cliente e clicar em "Faturar
  /// selecionadas" faturava ordens que o operador não estava mais vendo
  /// (gates da Onda 1).
  final Set<int> _selected = <int>{};

  /// Assinatura da lista exibida — muda ⇒ a seleção não vale mais.
  String _selectionScope = '';

  /// Aba refletida na tela — evita reload redundante quando o BLoC muda a
  /// aba sozinho (ex.: pós-faturamento cai em Faturadas).
  String _status = 'A';

  /// Pesquisa avançada (D-BA9/D-BA10 — piloto de tela de processo): critérios
  /// servidos pela API; falha ao carregar = sem botão (a tela nunca quebra).
  late final SearchCriteriaDatasource _searchDatasource;
  List<SearchCriterion> _searchCriteria = const [];

  @override
  void initState() {
    super.initState();
    _bloc = Modular.get<ServiceOrderBloc>()
      ..add(const ServiceOrderListRequested(status: 'A', filter: ''));
    _datasource = Modular.get<ServiceOrderDatasource>();
    _searchDatasource = Modular.get<SearchCriteriaDatasource>();
    _loadSearchCriteria();
    _tabs = TabController(length: 2, vsync: this);
    _tabs.addListener(() {
      if (_tabs.indexIsChanging) return;
      final status = _statuses[_tabs.index];
      if (status != _status) {
        _selected.clear();
        _status = status;
        _bloc.add(ServiceOrderListRequested(status: status));
      }
    });
  }

  @override
  void dispose() {
    // D-F160 (= Q-F168 (a), Valdo 2026-10-13 — R5-SOC-01): a parada dos lotes
    // é do MÓDULO (onDispose — só ao navegar para outra tela). O dispose da
    // PÁGINA também roda quando a janela cruza 1100 px (o layout troca de
    // RouterOutlet e recria a página) — parar aqui calava o lote sem o
    // operador sair.
    _tabs.dispose();
    _filter.dispose();
    super.dispose();
  }

  /// D-F184 (= Q-F192 (a), Valdo 2026-10-13 — R11-SOC-03): a DECISÃO que o
  /// operador confirmou num diálogo vai ao bloc se ELE está vivo — não pelo
  /// `mounted` da página: os diálogos abrem no Navigator raiz e sobrevivem à
  /// página recriada (cruzar 1100 px — D-F160); o bloc é o singleton do
  /// módulo e só fecha no onDispose (R5-ADV-07: `add` num bloc fechado lança
  /// StateError). O servidor confere tudo de novo (o plano relido — D-F149).
  /// Entre DOIS diálogos encadeados (D-F189): o 2º abre pelo Navigator RAIZ e
  /// a cadeia segue se o bloc está vivo (R13-SOC-03) — não pelo `mounted`.
  void _dispatch(ServiceOrderEvent event) {
    if (!_bloc.isClosed) _bloc.add(event);
  }

  /// D-F182: o prefixo "OS N: " do desfecho de um ato cuja tela saiu.
  String _about(int? orderId) =>
      orderId == null ? '' : 'forms.serviceOrder.outcomeOfOrder'.tr(args: ['$orderId']);

  // -------------------------------------------------------------------
  // Ações da lista
  // -------------------------------------------------------------------

  /// FAB "Abrir OS": lookup de cliente → POST (409 da trava D5 vira
  /// dialog de validação com a mensagem da API, via one-shot + ponte).
  Future<void> _openNewOrder() async {
    final picked = await showSetesLookup<ServiceCustomerLookup>(
      context: context,
      title: 'lookup.customers'.tr(),
      filterHint: 'register.filterHint'.tr(),
      emptyText: 'register.emptyList'.tr(),
      onSearch: _datasource.customers,
      itemId: (c) => c.id,
      itemLabel: (c) => c.display,
    );
    // R5-ADV-07 + D-F184: a página pode ter sido recriada durante o diálogo —
    // a escolha vai se o bloc está vivo
    if (picked != null) _dispatch(ServiceOrderOpenRequested(picked.id));
  }

  /// Rotina Mensal: dialog Mês/Ano → POST /monthly-run (o relatório volta
  /// no one-shot [ServiceOrderMonthlyRunDone]).
  Future<void> _openMonthlyRun() async {
    final competence = await showDialog<(int, int)>(
      context: context,
      builder: (_) => const _MonthlyRunDialog(),
    );
    // R5-ADV-07 + D-F184
    if (competence != null) {
      _dispatch(ServiceOrderMonthlyRunRequested(
          year: competence.$1, month: competence.$2));
    }
  }

  /// RELATÓRIO da rotina mensal — dialog INFORMATIVO próprio (estrutura de
  /// linhas + erros por cliente), mantido fora da ponte por decisão do
  /// framework (Onda B): não é feedback de desfecho simples.
  Future<void> _showMonthlyReport(MonthlyRunReport report) => showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: SetesText('forms.serviceOrder.monthlyReportTitle'.tr()),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SetesText('forms.serviceOrder.reportProcessed'
                      .tr(args: ['${report.processed}'])),
                  const SizedBox(height: 4),
                  SetesText('forms.serviceOrder.reportOpened'
                      .tr(args: ['${report.opened}'])),
                  const SizedBox(height: 4),
                  SetesText('forms.serviceOrder.reportInjected'
                      .tr(args: ['${report.injected}'])),
                  const SizedBox(height: 4),
                  SetesText('forms.serviceOrder.reportSkipped'
                      .tr(args: ['${report.skipped}'])),
                  if (report.errors.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    SetesText.title('forms.serviceOrder.reportErrors'.tr()),
                    const SizedBox(height: 4),
                    for (final error in report.errors)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: SetesText('forms.serviceOrder.reportErrorRow'
                            .tr(args: ['${error.customerId}', error.message])),
                      ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            SetesButton(
              label: 'register.close'.tr(),
              kind: SetesButtonKind.text,
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
          ],
        ),
      );

  // -------------------------------------------------------------------
  // Lista (abas Abertas × Faturadas)
  // -------------------------------------------------------------------

  Future<void> _loadSearchCriteria() async {
    try {
      final criteria = await _searchDatasource.criteria();
      if (mounted) setState(() => _searchCriteria = criteria);
    } catch (_) {
      // sem critérios = sem botão; o filtro rápido segue funcionando
    }
  }

  void _applyCriteria(SearchCriteriaValues criteria) =>
      _dispatch(ServiceOrderListRequested(criteria: criteria));

  Future<void> _openAdvancedSearch(SearchCriteriaValues current) async {
    final values = await showAdvancedSearch(
      context: context,
      criteria: _searchCriteria,
      current: current,
      datasource: _searchDatasource,
    );
    // R5-ADV-07 + D-F189 (= Q-F195-SOC-03 (a)): os critérios vão ao BLOC (o estado da lista é dele) — pelo `_dispatch` (bloc vivo)
    if (values != null) _applyCriteria(values);
  }

  Widget _buildList(ServiceOrderListState state) {
    _status = state.status;
    // O estado de LOADING é emitido com page=1/pageSize=null/filter='' — se
    // entrasse na assinatura, qualquer recarga (inclusive a que acontece logo
    // depois do lote) limparia a seleção e a promessa de "repetir só as
    // recusadas" morreria. Só lista que NÃO está em loading define o escopo. LD-ADV-11 = LD-SOC-04 (gates do último delta): a FALHA
    // de carga ENTRA na assinatura — ela carrega a mesma página/tamanho do pedido (PSO-ADV-01), então a falha da recarga do fim do lote
    // tem a assinatura da lista que a seleção marcou (PSO-ADV-02 segue fechado) e a falha de uma troca de página/filtro LIMPA a seleção
    // (o lote nunca fica armado com OS que a tela não mostra).
    if (!state.loading) {
      // Critério da pesquisa avançada muda a lista vista ⇒ entra na assinatura.
      final scope = '${state.status}|${state.page}|${state.pageSize}|'
          '${state.filter}|${state.criteria.toQueryJson()}';
      if (scope != _selectionScope) {
        _selectionScope = scope;
        _selected.clear();
      }
    }
    final tabIndex = _statuses.indexOf(state.status);
    if (_tabs.index != tabIndex) _tabs.index = tabIndex;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text('register.listTitle'.tr(args: [widget.title])),
        actions: [
          // Faturar em LOTE (D6) — só na aba Abertas e só para quem tem o
          // privilégio FATURAR; desabilitado enquanto nada está marcado E
          // enquanto a lista está em loading (H1 do gate da Rodada 5: o lote em
          // andamento mantém a seleção — para repetir só as recusadas — e um 2º
          // clique disparava outro lote igual em paralelo).
          if (state.status == 'A' && CurrentInterface.can('FATURAR'))
            IconButton(
              icon: Badge(
                isLabelVisible: _selected.isNotEmpty,
                label: SetesText('${_selected.length}'),
                child: const Icon(Icons.receipt_long_outlined),
              ),
              tooltip: 'forms.serviceOrder.batchInvoice'.tr(),
              onPressed: _selected.isEmpty || state.loading
                  ? null
                  : _invoiceSelected,
            ),
          // Onda 3: "Transmitir pendentes" — só na aba Faturadas e só para
          // quem tem TRANSMITIR; gated pelo loading (H1: o lote em andamento
          // mantém a lista em loading — sem duplo disparo pela AppBar).
          if (state.status == 'F' && CurrentInterface.can('TRANSMITIR'))
            IconButton(
              icon: const Icon(Icons.cloud_upload_outlined),
              tooltip: 'forms.serviceOrder.fiscalTransmitPending'.tr(),
              onPressed: state.loading
                  ? null
                  : () =>
                      _bloc.add(const ServiceOrderFiscalPendingRequested()),
            ),
          if (_searchCriteria.isNotEmpty)
            IconButton(
              tooltip: 'search.title'.tr(),
              onPressed: () => _openAdvancedSearch(state.criteria),
              icon: Badge(
                isLabelVisible: !state.criteria.isEmpty,
                label: SetesText('${state.criteria.values.length}'),
                child: const Icon(Icons.manage_search),
              ),
            ),
          // D-F177 (= Q-F185 (a)): travado pelo loading, como os botões de lote
          // (H1) — dava para disparar a rotina mensal com um lote no ar
          IconButton(
            icon: const Icon(Icons.play_circle_outline),
            tooltip: 'forms.serviceOrder.monthlyRun'.tr(),
            onPressed: state.loading ? null : _openMonthlyRun,
          ),
          const RegisterConfigButton(moduleKey: 'service-orders'),
        ],
      ),
      // FAB = Abrir OS (lookup de cliente + POST — padrão Icons.add)
      floatingActionButton: FloatingActionButton(
        tooltip: 'forms.serviceOrder.openOs'.tr(),
        onPressed: _openNewOrder,
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          // Abas no CORPO (mesmo padrão de categories — no bottom da
          // AppBar as cores do tema sumiam no fundo primário).
          TabBar(
            controller: _tabs,
            tabs: [
              Tab(text: 'forms.serviceOrder.tabOpen'.tr()),
              Tab(text: 'forms.serviceOrder.tabInvoiced'.tr()),
            ],
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SetesTextField(
                    label: 'register.filter'.tr(),
                    hint: 'register.filterHint'.tr(),
                    controller: _filter,
                    suffixIcon: Icons.search,
                    onSuffixPressed: _search,
                    onSubmitted: (_) => _search(),
                  ),
                  if (!state.criteria.isEmpty) ...[
                    const SizedBox(height: 8),
                    SearchCriteriaChips(
                      criteria: _searchCriteria,
                      values: state.criteria,
                      onChanged: _applyCriteria,
                    ),
                  ],
                  const SizedBox(height: 16),
                  Expanded(child: _buildListBody(state)),
                  // Barra de paginação compartilhada (Onda 4) no rodapé —
                  // só aparece com os metadados da API no estado.
                  if (state.pageSize != null && state.total != null) ...[
                    const Divider(height: 1),
                    const SizedBox(height: 4),
                    RegisterPagingBar(
                      page: state.page,
                      pageSize: state.pageSize!,
                      total: state.total!,
                      configModuleKey: 'service-orders',
                      onPageChanged: (page) => _bloc
                          .add(ServiceOrderListRequested(page: page)),
                      onPageSizeChanged: (size) => _bloc
                          .add(ServiceOrderListRequested(pageSize: size)),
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

  void _toggleSelection(int orderId) => setState(() {
        if (!_selected.remove(orderId)) _selected.add(orderId);
      });

  /// LOTE (D6/D7): as condições são as MESMAS para todas as marcadas — o
  /// dialog é o do faturamento avulso, porque a decisão é a mesma (forma,
  /// parcelas, vencimento). Quem precisa de forma diferente faz dois lotes.
  /// D27: não há teto na tela — o bloc fatia a seleção em blocos do tamanho
  /// que a API aceita e agrega os relatórios.
  Future<void> _invoiceSelected() async {
    final ids = _selected.toList()..sort();
    if (ids.isEmpty) return;
    final input = await showDialog<ServiceOrderInvoiceInput>(
      context: context,
      builder: (_) =>
          _InvoiceDialog(datasource: _datasource, batchCount: ids.length),
    );
    if (input == null) return;
    _dispatch(ServiceOrderBatchInvoiceRequested(orderIds: ids, input: input));   // D-F184
  }

  /// RELATÓRIO do lote — informativo próprio (mesmo tratamento da rotina
  /// mensal): as recusadas aparecem com o motivo da API, uma por linha. A
  /// seleção só é limpa DEPOIS de o operador ver o relatório.
  /// D-F187: as linhas citam o NÚMERO que a tela mostra de cada OS ([numbers]), nunca a chave interna.
  Future<void> _showBatchReport(BatchInvoiceReport report, Map<int, int> numbers) async {
    String shown(int orderId) => '${numbers[orderId] ?? orderId}';
    final recusadas = report.results.where((r) => !r.ok).toList();
    final faturadas = report.results.where((r) => r.ok).toList();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: SetesText('forms.serviceOrder.batchReportTitle'.tr()),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SetesText('forms.serviceOrder.batchRequested'
                    .tr(args: ['${report.requested}'])),
                const SizedBox(height: 4),
                SetesText('forms.serviceOrder.batchFailed'
                    .tr(args: ['${report.failed}'])),
                // "faturada" não quer dizer "cobrada": contenção, carteira
                // ausente ou duplicada deixam a nota sem baixa e sem boleto.
                // D26: a cobrança PARCIAL (1 de 3 parcelas) também conta.
                if (report.uncharged > 0) ...[
                  const SizedBox(height: 4),
                  SetesText('forms.serviceOrder.batchUncharged'
                      .tr(args: ['${report.uncharged}'])),
                ],
                if (report.partiallyCharged > 0) ...[
                  const SizedBox(height: 4),
                  SetesText('forms.serviceOrder.batchPartiallyCharged'
                      .tr(args: ['${report.partiallyCharged}'])),
                ],
                // D25/D27: recusadas que valem repetir — a API já tentou de
                // novo a contenção uma vez; daqui em diante é o operador.
                if (report.retryable > 0) ...[
                  const SizedBox(height: 4),
                  SetesText('forms.serviceOrder.batchRetryable'
                      .tr(args: ['${report.retryable}'])),
                ],
                // D-IB75: faturadas SEM o grupo IBS/CBS (antes da obrigação a nota sai sem ele) — o motivo vai em cada linha
                if (report.ibscbsOmitted > 0) ...[
                  const SizedBox(height: 4),
                  SetesText('forms.serviceOrder.batchIbscbsOmitted'
                      .tr(args: ['${report.ibscbsOmitted}'])),
                ],
                // D13: com o vencimento vindo do contrato de cada ordem, as
                // datas DIVERGEM — o operador precisa ver qual ordem ficou
                // com qual vencimento, senão o lote vira caixa-preta.
                if (faturadas.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  SetesText.title('forms.serviceOrder.batchInvoiced'
                      .tr(args: ['${report.invoiced}'])),
                  const SizedBox(height: 4),
                  for (final linha in faturadas)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      // D26: linha cobrada por inteiro fica como sempre; a
                      // parcial (ou não cobrada) mostra "cobradas x/n".
                      child: SetesText(linha.uncharged
                          ? 'forms.serviceOrder.batchInvoicedRowCharged'
                              .tr(args: [
                              shown(linha.orderId),
                              isoDateToDisplay(linha.dtExpiration),
                              linha.invoiceNumber,
                              '${linha.chargedParcels}',
                              '${linha.chargeableParcels}',
                            ])
                          : 'forms.serviceOrder.batchInvoicedRow'.tr(args: [
                              shown(linha.orderId),
                              isoDateToDisplay(linha.dtExpiration),
                              linha.invoiceNumber,
                            ])),
                    ),
                  // D-IB75: o motivo por linha — só das que saíram sem o grupo
                  for (final linha in faturadas.where((l) => l.ibscbsOmitted))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: SetesText('forms.serviceOrder.batchIbscbsOmittedRow'.tr(args: [
                        shown(linha.orderId),
                        linha.ibscbs!.reasonsText,
                      ])),
                    ),
                ],
                if (recusadas.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  SetesText.title('forms.serviceOrder.batchRefused'.tr()),
                  const SizedBox(height: 4),
                  for (final linha in recusadas)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: SetesText(linha.retryable
                          ? 'forms.serviceOrder.batchRefusedRowRetry'
                              .tr(args: [shown(linha.orderId), linha.error.tr()])
                          : 'forms.serviceOrder.batchRefusedRow'
                              .tr(args: [shown(linha.orderId), linha.error.tr()])),
                    ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          SetesButton(
            label: 'register.close'.tr(),
            kind: SetesButtonKind.text,
            onPressed: () => Navigator.of(dialogContext).pop(),
          ),
        ],
      ),
    );
    if (!mounted) return;
    // As faturadas saíram da aba Abertas; as recusadas CONTINUAM marcadas,
    // para o operador corrigir e repetir só elas.
    setState(() => _selected
        .removeWhere((id) => !recusadas.any((r) => r.orderId == id)));
  }

  void _search() =>
      _bloc.add(ServiceOrderListRequested(filter: _filter.text.trim()));

  Widget _buildListBody(ServiceOrderListState state) {
    if (state.loading) return const SetesCircularProgressIndicator();
    if (state.loadFailed) {
      // D-F206: a carga falhou — o erro com "Tentar novamente" (o diálogo da ponte já disse o porquê), nunca a lista vazia
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 48, color: Theme.of(context).colorScheme.error),
            const SizedBox(height: 12),
            SetesText('register.loadFailed'.tr()),
            const SizedBox(height: 16),
            SetesButton(
              label: 'register.retry'.tr(),
              icon: Icons.refresh,
              onPressed: () => _dispatch(ServiceOrderListRequested(
                  status: state.status, filter: state.filter, page: state.page, pageSize: state.pageSize)),
            ),
          ],
        ),
      );
    }
    if (state.items.isEmpty) {
      return Center(child: SetesText('register.emptyList'.tr()));
    }
    // Onda C da densidade (2026-10-20): tabela no desktop (uma linha por OS,
    // colunas alinhadas pelo tipo), item de duas linhas no celular — a peça
    // decide pela largura disponível (mesmo corte do menu, D-DL7). A seleção
    // do lote (D6/D7) e o selo fiscal seguem os mesmos nas duas formas.
    final selectable = state.status == 'A' && CurrentInterface.can('FATURAR');
    return SetesDataList<ServiceOrderListItem>(
      items: state.items,
      codeOf: (order) => '${order.number ?? order.id}',
      codeLabel: 'forms.serviceOrder.colNumber'.tr(),
      cellsOf: (order) => [
        order.customerName ?? '',
        order.invoiceNumber == null
            ? ''
            : 'forms.serviceOrder.listInvoiceCell'.tr(args: [order.invoiceNumber!]),
        isoDateToDisplay(order.dtRecord),
        '${order.itemsCount}',
        setesMoney(order.totalValue),
      ],
      columns: [
        SetesListColumn('forms.serviceOrder.colCustomer'.tr()),
        SetesListColumn('forms.serviceOrder.colInvoice'.tr(), flex: 1),
        SetesListColumn('forms.serviceOrder.colDate'.tr(),
            kind: SetesColumnKind.date),
        SetesListColumn('forms.serviceOrder.colItems'.tr(),
            kind: SetesColumnKind.number),
        SetesListColumn('forms.serviceOrder.colTotal'.tr(),
            kind: SetesColumnKind.number),
      ],
      // No celular o subtítulo continua a frase de sempre ("Nota N · data ·
      // Itens: N · Total: R$ …"), não as células cruas da tabela.
      subtitleOf: (order) => [
        if (order.invoiceNumber != null)
          'forms.serviceOrder.listInvoiceCell'.tr(args: [order.invoiceNumber!]),
        isoDateToDisplay(order.dtRecord),
        'forms.serviceOrder.itemsCountRow'.tr(args: ['${order.itemsCount}']),
        'forms.serviceOrder.totalRow'.tr(args: [setesMoney(order.totalValue)]),
      ].where((cell) => cell.isNotEmpty).join(' · '),
      trailingOf: (order) => order.fiscalState == null ? null : _fiscalSeal(order),
      trailingLabel: 'forms.serviceOrder.colFiscal'.tr(),
      onToggle: selectable ? (order) => _toggleSelection(order.id) : null,
      isSelected: (order) => _selected.contains(order.id),
      onTap: (order) => _bloc.add(ServiceOrderViewRequested(order.id)),
    );
  }

  /// Selo da situação da NFS-e na linha (molde do selo de status do settlements).
  Widget _fiscalSeal(ServiceOrderListItem order) {
    final scheme = Theme.of(context).colorScheme;
    final (background, foreground) = switch (order.fiscalState) {
      'authorized' => (scheme.primaryContainer, scheme.onPrimaryContainer),
      'rejected' || 'failed' => (scheme.errorContainer, scheme.onErrorContainer),
      'in_flight' ||
      'cancel_in_flight' =>
        (scheme.tertiaryContainer, scheme.onTertiaryContainer),
      _ => (scheme.surfaceContainerHighest, scheme.onSurfaceVariant),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: SetesText(
        fiscalSealLabel(order.fiscalState!,
            nfseNumber: order.nfseNumber,
            environment: order.fiscalEnvironment),
        style: TextStyle(color: foreground, fontSize: 12),
      ),
    );
  }

  // -------------------------------------------------------------------
  // Detalhe da OS
  // -------------------------------------------------------------------

  Widget _buildDetail(ServiceOrderDetailState state) => _ServiceOrderDetailView(
        key: ValueKey('service-order-${state.order.id}'),
        title: widget.title,
        state: state,
        datasource: _datasource,
        onBack: () => _dispatch(const ServiceOrderBackToListPressed()),
        onCancel: () =>
            _dispatch(ServiceOrderCancelRequested(state.order.id)),
        onItemSave: (itemId, input) => _dispatch(ServiceOrderItemSaveRequested(
            orderId: state.order.id, itemId: itemId, input: input)),
        onItemRemove: (itemId) => _dispatch(ServiceOrderItemRemoveRequested(
            orderId: state.order.id, itemId: itemId)),
        onInvoice: (input) => _dispatch(ServiceOrderInvoiceRequested(
            orderId: state.order.id, input: input)),
        // D-F140: todo cancelamento passa pelo PLANO (Cancelar nota, Cancelar
        // NFS-e, Aplicar o cancelamento — um fluxo só)
        onCancelInvoice: () =>
            _dispatch(ServiceOrderCancelFlowRequested(state.order.id)),
        onTransmit: () =>
            _dispatch(ServiceOrderTransmitRequested(state.order.id)),
        onFiscalRefresh: () =>
            _dispatch(ServiceOrderFiscalRefreshRequested(state.order.id)),
        onFiscalXml: () =>
            _dispatch(ServiceOrderFiscalXmlRequested(state.order.id)),
        onFiscalDanfse: () =>
            _dispatch(ServiceOrderFiscalDanfseRequested(state.order.id)),
        onKeepInvoice: () => _askKeepInvoice(state.order),
      );

  /// D-F140/D-F141: o PLANO de cancelamento decide o passo seguinte — a
  /// página só traduz: bloqueios do ERP (ou caixa fechado) → lista e para;
  /// cancelável → motivo → cancelar a nota; NFS-e AUTORIZADA como único
  /// impedimento → confirmar → motivo → cancelar no fisco e depois a nota
  /// (a saga — D-F139); reconferir → oferecer a reconferência; em voo →
  /// aviso (a mensagem do servidor).
  Future<void> _onCancelPlan(ServiceOrderCancelPlan plan) async {
    final number = plan.invoiceNumber ?? '${plan.orderId}';
    final fiscalMessages = [
      for (final b in plan.blocks)
        if (b.field == 'fiscal') b.message,
    ];
    if (plan.localBlocks.isNotEmpty || plan.cashierOpen == false) {
      final lines = [
        for (final b in plan.localBlocks) '• ${b.message}',
        if (plan.cashierOpen == false) '• ${'forms.serviceOrder.cancelNeedsCashier'.tr()}',
        for (final m in fiscalMessages) '• $m',
      ].join('\n');
      await showValidationFeedback(
          context, '${'forms.serviceOrder.cancelInvoiceBlocked'.tr()}\n$lines');
      return;
    }
    final barrier = plan.fiscalBarrier;
    if (barrier == null) {
      // defesa em profundidade (F2B-SOC-07/ADV-09): sem barreira E sem
      // bloqueio, mas o servidor disse que não cabe — não pede o motivo
      if (!plan.cancellable) {
        await showValidationFeedback(context, 'forms.serviceOrder.cancelInvoiceBlocked'.tr());
        return;
      }
      final reason = await showCancelInvoiceDialog(context, number);
      if (reason == null) return;
      _dispatch(ServiceOrderCancelConfirmed(   // D-F184
          orderId: plan.orderId, reason: reason, atAuthority: false));
      return;
    }
    switch (barrier.kind) {
      case FiscalBarrierKind.authorized:
        if (!plan.onlyAuthorityStands) break;
        // D-F189 (= Q-F195-SOC-03 (a)): o 2º diálogo da cadeia abre pelo Navigator RAIZ (vive com o app) — o "sim" do 1º não se perde
        // com a página recriada no meio (cruzar 1100 px — D-F160)
        final root = Navigator.of(context, rootNavigator: true).context;
        final decision = await askDecision(
          context,
          message: 'forms.serviceOrder.cancelAtAuthorityAsk'.tr(args: [number]),
          yesLabel: 'forms.serviceOrder.fiscalCancel'.tr(),
        );
        // R13-SOC-03 (gate socrático da Rodada 13): a cadeia segue se o BLOC está vivo (a regra da D-F184) — com o módulo fora (o bloc
        // fechado no onDispose), o motivo seria pedido à toa e descartado
        if (decision != SetesDecision.yes || _bloc.isClosed || !root.mounted) return;
        final reason = await showCancelInvoiceDialog(root, number);
        if (reason == null) return;
        _dispatch(ServiceOrderCancelConfirmed(   // D-F184
            orderId: plan.orderId, reason: reason, atAuthority: true));
        return;
      case FiscalBarrierKind.reconfirm:
        final decision = await askDecision(
          context,
          message: '${fiscalMessages.join('\n')}\n\n${'forms.serviceOrder.fiscalReconfirmAsk'.tr()}',
          yesLabel: 'forms.serviceOrder.fiscalReconfirm'.tr(),
        );
        if (decision == SetesDecision.yes) {
          _dispatch(ServiceOrderFiscalReconfirmRequested(plan.orderId));   // D-F184
        }
        return;
      case FiscalBarrierKind.inFlight:
      case FiscalBarrierKind.cancelInFlight:
      case FiscalBarrierKind.unknown:
        break;
    }
    if (!mounted) return;
    await showInfoFeedback(context, fiscalMessages.join('\n'));
  }

  /// D-F67 "Manter a nota": NFS-e SUBSTITUÍDA no fisco (e105102) — dialog de
  /// motivo irmão do cancelamento, depois o bloc chama POST
  /// /api/billing/cancel-waiver e a seção recarrega com a decisão registrada.
  Future<void> _askKeepInvoice(ServiceOrderFull order) async {
    final reason =
        await showKeepInvoiceDialog(context, '${order.number ?? order.id}');
    if (reason == null) return;
    _dispatch(ServiceOrderFiscalCancelWaiverRequested(   // D-F184
        orderId: order.id, reason: reason));
  }

  /// DANFSe → nova aba (Flutter Web), como o PDF do boleto. Sem navegador,
  /// avisa pela ponte. D-F189 (+ Q-F195-ADV-01 (a)): com a tela em OUTRA OS,
  /// o aviso de indisponível leva "OS N:" e o documento que abriu é dito
  /// ("OS N: documento aberto em nova aba").
  Future<void> _openDanfse(String base64, String about) async {
    final ok = base64.isNotEmpty && await openBase64InNewTab(base64);
    _docOutcome(ok, about);
  }

  /// XML autorizado → nova aba (texto vira data URL application/xml).
  Future<void> _openXml(String xml, String about) async {
    final ok = xml.isNotEmpty &&
        await openBase64InNewTab(base64Encode(utf8.encode(xml)),
            mimeType: 'application/xml');
    _docOutcome(ok, about);
  }

  void _docOutcome(bool ok, String about) {
    if (!mounted) return;
    if (!ok) {
      showValidationFeedback(context, '$about${'forms.serviceOrder.fiscalDocUnavailable'.tr()}');
    } else if (about.isNotEmpty) {
      showInfoFeedback(context, '$about${'forms.serviceOrder.fiscalDocOpened'.tr()}');
    }
  }

  /// Lote "Transmitir pendentes", passo 2: confirma pela decisão TIPADA da
  /// ponte ("N notas sem NFS-e — transmitir agora?") e dispara o lote.
  Future<void> _askTransmitPending(
      List<ServiceOrderFiscalPending> pending) async {
    if (pending.isEmpty) {
      await showInfoFeedback(
          context, 'forms.serviceOrder.fiscalNothingPending'.tr());
      return;
    }
    // F2B-SOC-13: o teto do lote é dito na confirmação (nunca calado)
    final capped = pending.length >= fiscalBatchMaxNotes
        ? '\n${'forms.serviceOrder.fiscalBatchCapped'.tr(args: ['$fiscalBatchMaxNotes'])}'
        : '';
    final decision = await askDecision(
      context,
      message: '${'forms.serviceOrder.fiscalTransmitPendingAsk'.tr(args: ['${pending.length}'])}$capped',
      yesLabel: 'forms.serviceOrder.fiscalTransmit'.tr(),
    );
    if (decision != SetesDecision.yes) return;
    _dispatch(ServiceOrderFiscalTransmitBatchRequested(   // D-F184
        [for (final p in pending) p.orderId]));
  }

  /// Resumo do lote pela ponte: transmitidas/recusadas + uma linha por
  /// recusa (código do fisco ou da nossa regra + mensagem). D-F168 (= Q-F176
  /// (a)): o desfecho DESCONHECIDO tem contador e linha próprios ("incerta —
  /// consulte") — a NFS-e pode ter sido autorizada; nunca "recusada".
  /// D-F187: as linhas se identificam pelo nº da NOTA que a pendente trouxe
  /// ([noteNumbers]); sem ele, a referência da OS.
  Future<void> _showFiscalBatchSummary(FiscalTransmitBatchReport report, Map<int, String> noteNumbers) {
    String note(int orderId) => noteNumbers[orderId] ?? '$orderId';
    final stopped = report.stoppedBy;
    // D-F171 (= Q-F179 (a)): incertas e NÃO TENTADAS têm contador próprio, cada um só quando existe
    final summary = [
      [
        'forms.serviceOrder.fiscalBatchSummary'
            .tr(args: ['${report.transmitted}', '${report.refused}']),
        if (report.uncertain > 0)
          'forms.serviceOrder.fiscalBatchSummaryUncertainPart'.tr(args: ['${report.uncertain}']),
        if (report.notTried > 0)
          'forms.serviceOrder.fiscalBatchSummaryNotTriedPart'.tr(args: ['${report.notTried}']),
      ].join(' · '),
      // R7-SOC-02 (i): parado por desfechos DESCONHECIDOS seguidos = frase de incerteza (D-F166), nunca o "tente novamente" do servidor
      if (stopped != null)
        isUnknownAuthorityOutcome(stopped)
            ? 'forms.serviceOrder.fiscalBatchStoppedUncertain'.tr()
            : 'forms.serviceOrder.fiscalBatchStopped'.tr(args: [stopped.message.tr()]),
    ].join('\n');
    if (report.refused == 0 && report.uncertain == 0 && report.notTried == 0) {
      return showSuccessFeedback(
          context, 'forms.serviceOrder.fiscalBatchSummary',
          args: ['${report.transmitted}', '${report.refused}']);
    }
    final lines = [
      // R7-SOC-02 (iii): a incerta leva o código e o ref (como as recusadas — F2B-ADV-14)
      for (final r in report.uncertainRows)
        'forms.serviceOrder.fiscalBatchUncertainRow'.tr(args: [note(r.orderId)]) +
            (r.network ? ' (${'forms.serviceOrder.fiscalBatchNoResponse'.tr()})' : r.uncertainDetail),   // D-F176/D-F181 (frase neutra: rede, proxy ou tempo)
      for (final r in report.refusedRows)
        'forms.serviceOrder.fiscalBatchRefusedRow'.tr(args: [
          note(r.orderId),
          [r.code, r.message.tr()].where((s) => s.isNotEmpty).join(' — '),   // F2B-ADV-14
        ]),
      // R7-SOC-02 (ii) + D-F171: a não tentada diz que não foi tentada (nunca a frase da falha que parou o lote)
      for (final r in report.notTriedRows)
        'forms.serviceOrder.fiscalBatchNotTriedRow'.tr(args: [note(r.orderId)]),
    ].join('\n');
    return showInfoFeedback(context, '$summary\n$lines');
  }

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<ServiceOrderBloc, ServiceOrderState>(
        bloc: _bloc,
        listenWhen: (_, current) =>
            current is ServiceOrderActionSuccess ||
            current is ServiceOrderActionFailure ||
            current is ServiceOrderMonthlyRunDone ||
            current is ServiceOrderBatchInvoiceDone ||
            current is ServiceOrderFiscalXmlReady ||
            current is ServiceOrderFiscalDanfseReady ||
            current is ServiceOrderFiscalWarnings ||
            current is ServiceOrderFiscalPendingLoaded ||
            current is ServiceOrderFiscalBatchDone ||
            current is ServiceOrderCancelPlanReady ||
            current is ServiceOrderFiscalNotice,
        // PONTE de feedback (Framework de Mensagens): a tela nunca chama
        // ScaffoldMessenger/AlertDialog para desfecho — sucesso = SnackBar
        // via ponte (R1); falha = dialog (os 409 de negócio — trava D5,
        // ordem faturada — viram validação com a mensagem da API); 400 com
        // fields[] mostra a message do campo apontado (o dialog de ação já
        // fechou — sem campo montado para focar).
        listener: (context, state) {
          if (state is ServiceOrderMonthlyRunDone) {
            _showMonthlyReport(state.report);
            return;
          }
          if (state is ServiceOrderBatchInvoiceDone) {
            _showBatchReport(state.report, state.numbers);
            return;
          }
          // Onda 3 — one-shots fiscais
          if (state is ServiceOrderFiscalXmlReady) {
            _openXml(state.xml, _about(state.orderNumber));
            return;
          }
          if (state is ServiceOrderFiscalDanfseReady) {
            _openDanfse(state.pdfBase64, _about(state.orderNumber));
            return;
          }
          if (state is ServiceOrderFiscalWarnings) {
            showInfoFeedback(context, '${_about(state.orderNumber)}${state.warnings.map((w) => '• $w').join('\n')}');
            return;
          }
          if (state is ServiceOrderFiscalPendingLoaded) {
            _askTransmitPending(state.pending);
            return;
          }
          if (state is ServiceOrderFiscalBatchDone) {
            _showFiscalBatchSummary(state.report, state.noteNumbers);
            return;
          }
          if (state is ServiceOrderCancelPlanReady) {
            _onCancelPlan(state.plan);
            return;
          }
          if (state is ServiceOrderFiscalNotice) {
            final text = '${_about(state.orderNumber)}${state.messageKey.tr(args: state.args)}';
            // F2B-ADV-14: o detalhe pode ser chave i18n (core.errors.*)
            showInfoFeedback(context,
                state.detail == null || state.detail!.isEmpty ? text : '$text\n${state.detail!.tr()}');
            return;
          }
          if (state is ServiceOrderActionSuccess) {
            // D-IB75: a nota saiu sem o grupo IBS/CBS → os motivos (lista fechada da API) entram como último argumento
            final ibscbs = state.ibscbs;
            final args = [
              ...state.args,
              if (ibscbs?.leftWithoutGroup ?? false) ibscbs!.reasonsText,
            ];
            showSuccessFeedback(context, state.messageKey,
                args: args.isEmpty ? null : args, about: _about(state.orderNumber));
            return;
          }
          final failureState = state as ServiceOrderActionFailure;
          final failure = failureState.failure;
          final about = _about(failureState.orderNumber);
          if (failure.code == 'INVOICE_CANCEL_BLOCKED' &&
              failure.fields.isNotEmpty) {
            // Q-P4: um código, fields[] tipado com o que resolver antes
            final lines =
                failure.fields.map((f) => '• ${f.message}').join('\n');
            showValidationFeedback(context,
                '$about${'forms.serviceOrder.cancelInvoiceBlocked'.tr()}\n$lines');
          } else if (failure.code == 'FISCAL_DPS_REJECTED' &&
              failure.fields.isNotEmpty) {
            // Onda 3: fields[] = códigos E0xxx do fisco, um por linha. LE-SOC-05 = LE-ADV-06 (a regra do LD-SOC-01): na forma da nfse-api
            // o `field` é o nome técnico (`dps`/`event` — fiscal-api https-json.ts) e a mensagem já leva o código ("E0116: …") → só a
            // mensagem; outro `field` (o código, na forma antiga) segue na frente
            const technical = {'dps', 'event'};
            // LF-ADV-08: o fisco pode devolver a rejeição sem texto ({field:'dps', message:''}) — a linha "• " em branco não informa;
            // sem nenhuma linha com texto vale a mensagem principal da falha
            final lines = failure.fields
                .where((f) => f.message.trim().isNotEmpty)
                .map((f) => '• ${technical.contains(f.field) || f.field.isEmpty ? f.message : '${f.field}: ${f.message}'}')
                .join('\n');
            showValidationFeedback(context,
                '$about${'forms.serviceOrder.fiscalRejected'.tr()}\n${lines.isEmpty ? failure.message.tr() : lines}');
          } else if (failure.code == 'FISCAL_CANCEL_REFUSED' && failure.fields.isNotEmpty) {
            // PSO-ADV-08 (gate do passeio): o fisco recusou o cancelamento — a mensagem (que já traz a voz do fisco) + os códigos E do
            // fisco que ela ainda não cita, um por linha (o molde do FISCAL_DPS_REJECTED)
            showValidationFeedback(context, '$about${unanchoredFieldsText(failure, all: true)}');
          } else if (failure.fields.isNotEmpty && !isSearchCriteriaFailure(failure)) {
            // recusa de critério da pesquisa avançada cai no else (aviso "critério removido"). P-04 (passeio logado da F2b,
            // 2026-10-13) + D-F209: sem campo montado para ancorar — ver [unanchoredFieldsText]
            showValidationFeedback(context, '$about${unanchoredFieldsText(failure)}');
          } else {
            showFailureFeedback(context, failure, about: about);
          }
        },
        buildWhen: (_, current) =>
            current is ServiceOrderListState ||
            current is ServiceOrderDetailState,
        builder: (context, state) => switch (state) {
          ServiceOrderDetailState() => _buildDetail(state),
          ServiceOrderListState() => _buildList(state),
          _ => _buildList(const ServiceOrderListState(loading: true)),
        },
      );
}

/// Quantidade sem zeros à direita ('2' / '1,5') — pt-BR usa vírgula.
String _quantityText(double quantity) =>
    quantity == quantity.roundToDouble()
        ? '${quantity.toInt()}'
        : quantity.toString().replaceAll('.', ',');

/// Checagem de UM campo de dialog de ação: [validate] devolve a chave i18n
/// (ou texto pronto) da pendência; [focusNode]/[fieldKey] ancoram o retorno
/// do foco e a marca inline SÓ nele.
class _DialogCheck {
  const _DialogCheck({required this.validate, this.focusNode, this.fieldKey});

  final String? Function() validate;
  final FocusNode? focusNode;
  final GlobalKey<FormFieldState<String>>? fieldKey;
}

/// R3 — UMA pendência por vez nos dialogs de ação (mesma mecânica da
/// fábrica register_form_page): percorre as checagens NA ORDEM declarada
/// e, na PRIMEIRA mensagem, mostra o dialog da ponte → OK → marca SÓ o
/// campo pendente e devolve o foco a ele. true = tudo passou.
Future<bool> _firstPendingCheck(
    BuildContext context, List<_DialogCheck> checks) async {
  for (final check in checks) {
    final message = check.validate();
    if (message != null) {
      // .tr() em texto já traduzido devolve o próprio texto.
      await showValidationFeedback(context, message.tr());
      if (context.mounted) {
        check.fieldKey?.currentState?.validate();
        check.focusNode?.requestFocus();
      }
      return false;
    }
  }
  return true;
}

/// Detalhe da OS: cabeçalho (cliente/nº/data/status/total), itens e — na
/// ABERTA — ações de item, Cancelar OS (delete_outline na AppBar) e o
/// botão primário Gerar Faturamento. FATURADA é somente leitura, com nº
/// da fatura e data de emissão.
class _ServiceOrderDetailView extends StatelessWidget {
  const _ServiceOrderDetailView({
    required this.title,
    required this.state,
    required this.datasource,
    required this.onBack,
    required this.onCancel,
    required this.onItemSave,
    required this.onItemRemove,
    required this.onInvoice,
    required this.onCancelInvoice,
    required this.onTransmit,
    required this.onFiscalRefresh,
    required this.onFiscalXml,
    required this.onFiscalDanfse,
    required this.onKeepInvoice,
    super.key,
  });

  final String title;
  final ServiceOrderDetailState state;
  final ServiceOrderDatasource datasource;
  final VoidCallback onBack;
  final VoidCallback onCancel;
  final void Function(int? itemId, ServiceOrderItemInput input) onItemSave;
  final void Function(int itemId) onItemRemove;
  final void Function(ServiceOrderInvoiceInput input) onInvoice;
  final VoidCallback onCancelInvoice;

  // Onda 3 — seção "No fisco"
  final VoidCallback onTransmit;
  final VoidCallback onFiscalRefresh;
  final VoidCallback onFiscalXml;
  final VoidCallback onFiscalDanfse;

  /// D-F67 — "Manter a nota" com NFS-e substituída no fisco.
  final VoidCallback onKeepInvoice;

  ServiceOrderFull get order => state.order;
  bool get busy => state.saving;
  ServiceOrderFiscalView? get fiscal => state.fiscal;
  ServiceOrderFiscalEffect? get effect => state.effect;

  /// Cancelamento confirmado via decisão TIPADA da ponte (R4): Sim =
  /// cancelar a OS; Cancelar (ou fechar) = nada. Sem ação alternativa →
  /// sem botão Não.
  Future<void> _confirmCancel(BuildContext context) async {
    final decision = await askDecision(
      context,
      message: 'forms.serviceOrder.confirmCancel'.tr(),
      yesLabel: 'forms.serviceOrder.cancelOs'.tr(),
    );
    if (decision == SetesDecision.yes) onCancel();
  }

  Future<void> _openItemDialog(BuildContext context,
      {ServiceOrderItem? existing}) async {
    final input = await showDialog<ServiceOrderItemInput>(
      context: context,
      builder: (_) =>
          _ServiceOrderItemDialog(datasource: datasource, existing: existing),
    );
    if (input != null) onItemSave(existing?.id, input);
  }

  /// Remoção de item confirmada via decisão TIPADA da ponte (R4).
  Future<void> _confirmRemoveItem(
      BuildContext context, ServiceOrderItem item) async {
    final decision = await askDecision(
      context,
      message: 'register.confirmDelete'.tr(),
      yesLabel: 'register.delete'.tr(),
    );
    if (decision == SetesDecision.yes) onItemRemove(item.id);
  }

  Future<void> _openInvoiceDialog(BuildContext context) async {
    final input = await showDialog<ServiceOrderInvoiceInput>(
      context: context,
      builder: (_) => _InvoiceDialog(datasource: datasource, orderId: order.id),
    );
    if (input != null) onInvoice(input);
  }

  Widget _headerRow(String text, {TextStyle? style}) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: SetesText(text, style: style),
      );

  Widget _buildHeader(BuildContext context) {
    final theme = Theme.of(context);
    return SetesCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SetesText(
            order.customerName ?? '',
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          _headerRow('forms.serviceOrder.numberRow'
              .tr(args: ['${order.number ?? order.id}'])),
          _headerRow('forms.serviceOrder.dateRow'
              .tr(args: [isoDateToDisplay(order.dtRecord)])),
          _headerRow(order.isOpen
              ? 'forms.serviceOrder.statusOpen'.tr()
              : order.isCancelled
                  ? 'forms.serviceOrder.statusCancelled'.tr()
                  : 'forms.serviceOrder.statusInvoiced'.tr()),
          if (!order.isOpen) ...[
            if (order.invoiceNumber != null)
              _headerRow('forms.serviceOrder.invoiceNumberRow'
                  .tr(args: [order.invoiceNumber!])),
            if (order.dtEmission != null)
              _headerRow('forms.serviceOrder.dtEmissionRow'
                  .tr(args: [isoDateToDisplay(order.dtEmission)])),
          ],
          const SizedBox(height: 8),
          // Total em destaque — recalculado no servidor a cada operação.
          SetesText(
            'forms.serviceOrder.totalRow'
                .tr(args: [setesMoney(order.totalValue)]),
            style: theme.textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  Widget _buildItemTile(BuildContext context, ServiceOrderItem item) {
    final discount = item.discountValue;
    final subtitle = discount > 0
        ? 'forms.serviceOrder.itemRowDiscount'.tr(args: [
            _quantityText(item.quantity),
            setesMoney(item.unitValue),
            setesMoney(discount),
            setesMoney(item.total),
          ])
        : 'forms.serviceOrder.itemRow'.tr(args: [
            _quantityText(item.quantity),
            setesMoney(item.unitValue),
            setesMoney(item.total),
          ]);
    return SetesListTile(
      leading: CircleAvatar(child: SetesText('${item.productId}')),
      title: SetesText(item.productDescription ?? ''),
      subtitle: SetesText(subtitle),
      trailing: order.isOpen
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.edit),
                  tooltip: 'forms.serviceOrder.editItem'.tr(),
                  onPressed:
                      busy ? null : () => _openItemDialog(context, existing: item),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'forms.serviceOrder.removeItem'.tr(),
                  onPressed:
                      busy ? null : () => _confirmRemoveItem(context, item),
                ),
              ],
            )
          : null,
      onTap: order.isOpen && !busy
          ? () => _openItemDialog(context, existing: item)
          : null,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_rounded),
            onPressed: busy ? null : onBack,
          ),
          title: Text(title),
          actions: [
            // Q-G16: "Cancelar nota" vive no DOCUMENTO FATURADO (privilégio
            // CANCELAR na interface do ramo — service-orders, seed 52)
            // D-F140: o "Cancelar nota" abre o PLANO — quem decide é o servidor
            if (!order.isOpen &&
                !order.isCancelled &&
                CurrentInterface.can('CANCELAR'))
              IconButton(
                icon: const Icon(Icons.cancel_outlined),
                tooltip: 'forms.serviceOrder.cancelInvoice'.tr(),
                onPressed: busy ? null : onCancelInvoice,
              ),
            if (order.isOpen)
              IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: 'forms.serviceOrder.cancelOs'.tr(),
                onPressed: busy ? null : () => _confirmCancel(context),
              ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildHeader(context),
            // IB-3 (D-IB75/D-IB76): IBS/CBS — aberta = o que o faturamento faria HOJE (aviso antes da obrigação, recusa depois);
            // faturada = a declaração congelada na nota + a enviada e os valores do fisco (nfse-api). O cartão só renderiza
            IbscbsCard(
              preview: order.isOpen ? order.ibscbs?.preview : null,
              frozen: order.isOpen ? null : order.ibscbs?.frozen,
              fiscal: order.isOpen ? null : state.fiscal?.ibscbs,
              unavailable: order.ibscbs?.unavailable ?? false,
            ),
            // Onda 3: a nota da OS faturada tem vida no fisco
            if (!order.isOpen)
              ServiceOrderFiscalSection(
                state: state,
                onTransmit: onTransmit,
                onFiscalRefresh: onFiscalRefresh,
                onFiscalXml: onFiscalXml,
                onFiscalDanfse: onFiscalDanfse,
                onCancelInvoice: onCancelInvoice,
                onKeepInvoice: onKeepInvoice,
              ),
            const SizedBox(height: 16),
            SetesText.title('forms.serviceOrder.items'.tr()),
            const SizedBox(height: 8),
            if (order.items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: SetesText('register.emptyList'.tr()),
              )
            else
              for (final item in order.items) ...[
                _buildItemTile(context, item),
                const Divider(height: 1),
              ],
            if (order.isOpen) ...[
              const SizedBox(height: 8),
              SetesButton(
                label: 'forms.serviceOrder.addItem'.tr(),
                icon: Icons.add,
                onPressed: busy ? null : () => _openItemDialog(context),
              ),
              const SizedBox(height: 24),
              // Botão primário do processo: fatura interna + financeiro RA.
              // Q-G23: FATURAR na interface do ramo (a API exige; seed 53)
              if (CurrentInterface.can('FATURAR'))
                SetesButton(
                  label: 'forms.serviceOrder.generateInvoice'.tr(),
                  icon: Icons.receipt_long_outlined,
                  onPressed: busy ? null : () => _openInvoiceDialog(context),
                ),
            ],
          ],
        ),
      );
}

/// Dialog da Rotina Mensal: competência Mês (1–12, default corrente) +
/// Ano. Devolve (ano, mês) via Navigator.pop.
class _MonthlyRunDialog extends StatefulWidget {
  const _MonthlyRunDialog();

  @override
  State<_MonthlyRunDialog> createState() => _MonthlyRunDialogState();
}

class _MonthlyRunDialogState extends State<_MonthlyRunDialog> {
  late int _month;
  late final TextEditingController _year;
  final _yearFocus = FocusNode();
  final _yearKey = GlobalKey<FormFieldState<String>>();

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = now.month;
    _year = TextEditingController(text: '${now.year}');
  }

  @override
  void dispose() {
    _year.dispose();
    _yearFocus.dispose();
    super.dispose();
  }

  String? _validateYear(String? value) {
    final year = int.tryParse(value?.trim() ?? '');
    return (year == null || year < 2020 || year > 2100)
        ? 'forms.serviceOrder.yearInvalid'
        : null;
  }

  /// Valida via ponte — R3: UMA pendência por vez com foco no campo.
  Future<void> _confirm() async {
    final ok = await _firstPendingCheck(context, [
      _DialogCheck(
        validate: () => _validateYear(_year.text),
        focusNode: _yearFocus,
        fieldKey: _yearKey,
      ),
    ]);
    if (!ok || !mounted) return;
    Navigator.of(context).pop((int.parse(_year.text.trim()), _month));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: SetesText('forms.serviceOrder.monthlyRun'.tr()),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SetesDropdown<int>(
                label: 'forms.serviceOrder.month'.tr(),
                value: _month,
                items: const [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12],
                itemLabel: (month) => month.toString().padLeft(2, '0'),
                onChanged: (month) =>
                    setState(() => _month = month ?? _month),
              ),
              const SizedBox(height: 16),
              SetesTextField(
                label: 'forms.serviceOrder.year'.tr(),
                controller: _year,
                focusNode: _yearFocus,
                fieldKey: _yearKey,
                keyboardType: TextInputType.number,
                validator: (value) => _validateYear(value)?.tr(),
                onSubmitted: (_) => _confirm(),
              ),
            ],
          ),
        ),
        actions: [
          SetesButton(
            label: 'register.cancel'.tr(),
            kind: SetesButtonKind.text,
            onPressed: () => Navigator.of(context).pop(),
          ),
          SetesButton(
            label: 'forms.serviceOrder.run'.tr(),
            kind: SetesButtonKind.text,
            onPressed: _confirm,
          ),
        ],
      );
}

/// Dialog de item da OS: produto (lookup dos ATIVOS) + quantidade (>0,
/// default 1) + valor unitário (>=0) + desconto (>=0, opcional). Devolve
/// o [ServiceOrderItemInput] via Navigator.pop.
class _ServiceOrderItemDialog extends StatefulWidget {
  const _ServiceOrderItemDialog({required this.datasource, this.existing});

  final ServiceOrderDatasource datasource;
  final ServiceOrderItem? existing;

  @override
  State<_ServiceOrderItemDialog> createState() =>
      _ServiceOrderItemDialogState();
}

class _ServiceOrderItemDialogState extends State<_ServiceOrderItemDialog> {
  late final TextEditingController _quantity;
  late final TextEditingController _unitValue;
  late final TextEditingController _discountValue;
  final _quantityFocus = FocusNode();
  final _unitValueFocus = FocusNode();
  final _discountValueFocus = FocusNode();
  final _quantityKey = GlobalKey<FormFieldState<String>>();
  final _unitValueKey = GlobalKey<FormFieldState<String>>();
  final _discountValueKey = GlobalKey<FormFieldState<String>>();

  int? _productId;
  String _productDescription = '';

  bool get _editing => widget.existing != null;

  static String _decimalText(double value) =>
      value.toStringAsFixed(2).replaceAll('.', ',');

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _productId          = existing?.productId;
    _productDescription = existing?.productDescription ?? '';
    _quantity = TextEditingController(
        text: existing == null ? '1' : _quantityText(existing.quantity));
    _unitValue = TextEditingController(
        text: existing == null ? '' : _decimalText(existing.unitValue));
    _discountValue = TextEditingController(
        text: existing == null || existing.discountValue == 0
            ? ''
            : _decimalText(existing.discountValue));
  }

  @override
  void dispose() {
    _quantity.dispose();
    _unitValue.dispose();
    _discountValue.dispose();
    _quantityFocus.dispose();
    _unitValueFocus.dispose();
    _discountValueFocus.dispose();
    super.dispose();
  }

  Future<void> _pickProduct() async {
    final picked = await showSetesLookup<ServiceProductLookup>(
      context: context,
      title: 'lookup.products'.tr(),
      filterHint: 'register.filterHint'.tr(),
      emptyText: 'register.emptyList'.tr(),
      onSearch: widget.datasource.products,
      itemId: (p) => p.id,
      itemLabel: (p) => p.description,
    );
    if (picked != null) {
      setState(() {
        _productId          = picked.id;
        _productDescription = picked.description;
      });
    }
  }

  double? _parse(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.'));

  String? _validateQuantity(String? value) {
    final quantity = _parse(value ?? '');
    return (quantity == null || quantity <= 0)
        ? 'forms.serviceOrder.quantityInvalid'
        : null;
  }

  String? _validateUnitValue(String? value) {
    final unitValue = _parse(value ?? '');
    return (unitValue == null || unitValue < 0)
        ? 'forms.serviceOrder.unitValueInvalid'
        : null;
  }

  /// Desconto é OPCIONAL — válido SE preenchido (convenção setes_validators).
  String? _validateDiscount(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final discount = _parse(value);
    return (discount == null || discount < 0)
        ? 'forms.serviceOrder.discountInvalid'
        : null;
  }

  /// Valida via ponte — R3: UMA pendência por vez, na ORDEM dos campos,
  /// com foco no pendente (o lookup de produto não recebe foco/marca —
  /// padrão da fábrica para FK).
  Future<void> _confirm() async {
    final ok = await _firstPendingCheck(context, [
      _DialogCheck(
        validate: () => _productId == null
            ? 'register.requiredField'
                .tr(args: ['forms.serviceOrder.product'.tr()])
            : null,
      ),
      _DialogCheck(
        validate: () => _validateQuantity(_quantity.text),
        focusNode: _quantityFocus,
        fieldKey: _quantityKey,
      ),
      _DialogCheck(
        validate: () => _validateUnitValue(_unitValue.text),
        focusNode: _unitValueFocus,
        fieldKey: _unitValueKey,
      ),
      _DialogCheck(
        validate: () => _validateDiscount(_discountValue.text),
        focusNode: _discountValueFocus,
        fieldKey: _discountValueKey,
      ),
    ]);
    if (!ok || !mounted) return;
    Navigator.of(context).pop(ServiceOrderItemInput(
      productId:     _productId!,
      quantity:      _parse(_quantity.text)!,
      unitValue:     _parse(_unitValue.text)!,
      discountValue: _discountValue.text.trim().isEmpty
          ? null
          : _parse(_discountValue.text),
    ));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: SetesText(_editing
            ? 'forms.serviceOrder.editItem'.tr()
            : 'forms.serviceOrder.addItem'.tr()),
        // Grade responsiva (densidade, 2026-10-20): serviço na linha inteira,
        // quantidade, valor e desconto em um terço cada (faixa média, 640 px).
        content: SizedBox(
          width: 640,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SetesFormGrid(items: [
                SetesFormGridItem(
                  size: SetesFieldSize.full,
                  child: SetesLookupField(
                    label: 'forms.serviceOrder.product'.tr(),
                    display: _productDescription,
                    onSearch: _pickProduct,
                  ),
                ),
                SetesFormGridItem(
                  size: SetesFieldSize.small,
                  child: SetesTextField(
                    label: 'forms.serviceOrder.quantity'.tr(),
                    controller: _quantity,
                    focusNode: _quantityFocus,
                    fieldKey: _quantityKey,
                    autofocus: _editing,
                    keyboardType: TextInputType.number,
                    validator: (value) => _validateQuantity(value)?.tr(),
                  ),
                ),
                SetesFormGridItem(
                  size: SetesFieldSize.small,
                  child: SetesTextField(
                    label: 'forms.serviceOrder.unitValue'.tr(),
                    controller: _unitValue,
                    focusNode: _unitValueFocus,
                    fieldKey: _unitValueKey,
                    keyboardType: TextInputType.number,
                    validator: (value) => _validateUnitValue(value)?.tr(),
                  ),
                ),
                SetesFormGridItem(
                  size: SetesFieldSize.small,
                  child: SetesTextField(
                    label: 'forms.serviceOrder.discountValue'.tr(),
                    controller: _discountValue,
                    focusNode: _discountValueFocus,
                    fieldKey: _discountValueKey,
                    keyboardType: TextInputType.number,
                    validator: (value) => _validateDiscount(value)?.tr(),
                    onSubmitted: (_) => _confirm(),
                  ),
                ),
              ]),
            ],
          ),
        ),
        actions: [
          SetesButton(
            label: 'register.cancel'.tr(),
            kind: SetesButtonKind.text,
            onPressed: () => Navigator.of(context).pop(),
          ),
          SetesButton(
            label: 'register.save'.tr(),
            kind: SetesButtonKind.text,
            onPressed: _confirm,
          ),
        ],
      );
}

/// Dialog Gerar Faturamento: forma de pagamento (lookup dos payment types
/// com enable='S'), parcelas (1–99, default 1) e vencimento pré-preenchido
/// com a SUGESTÃO da API (5º dia útil) porém LIVREMENTE editável — DP1:
/// o usuário decide. Devolve o [ServiceOrderInvoiceInput].
class _InvoiceDialog extends StatefulWidget {
  const _InvoiceDialog({
    required this.datasource,
    this.orderId,
    this.batchCount,
  });

  final ServiceOrderDatasource datasource;

  /// Quantidade de ordens quando o dialog abre para o LOTE — habilita o modo
  /// "vencimento pelo contrato de cada ordem" (D13), que é o normal da
  /// cobrança mensal. null = faturamento de UMA ordem.
  final int? batchCount;

  /// Ordem sendo faturada — leva o vencimento do CONTRATO dela como default
  /// (D12). No LOTE não existe uma ordem só, então vem null e o default é o
  /// genérico (cada cliente pode ter o seu dia — Q-P8).
  final int? orderId;

  @override
  State<_InvoiceDialog> createState() => _InvoiceDialogState();
}

class _InvoiceDialogState extends State<_InvoiceDialog> {
  late final TextEditingController _parcels;
  final _dtExpiration = TextEditingController();
  final _parcelsFocus = FocusNode();
  final _dtExpirationFocus = FocusNode();
  final _parcelsKey = GlobalKey<FormFieldState<String>>();
  final _dtExpirationKey = GlobalKey<FormFieldState<String>>();

  int? _paymentTypeId;
  String _paymentTypeDescription = '';

  /// D13/D14: no LOTE, cada ordem usa as condições do SEU contrato — dia de
  /// vencimento e forma de pagamento. O operador só informa quando quer
  /// SOBREPOR isso para todas as ordens.
  bool _dueFromContract = true;

  bool get _isBatch => widget.batchCount != null;

  /// Vencimento derivado do contrato de cada ordem (só existe no lote).
  bool get _useContractDue => _isBatch && _dueFromContract;

  @override
  void initState() {
    super.initState();
    _parcels = TextEditingController(text: '1');
    // No lote o campo nasce vazio (a data vem de cada contrato); numa ordem só,
    // a sugestão preenche o default.
    if (!_isBatch) _loadSuggestion();
  }

  @override
  void dispose() {
    _parcels.dispose();
    _dtExpiration.dispose();
    _parcelsFocus.dispose();
    _dtExpirationFocus.dispose();
    super.dispose();
  }

  /// Prefixa o vencimento com a sugestão do mês corrente (só o DEFAULT —
  /// DP1); falha da consulta deixa o campo vazio para o usuário digitar.
  Future<void> _loadSuggestion() async {
    try {
      final now = DateTime.now();
      final iso =
          await widget.datasource.expirationSuggestion(now.year, now.month,
              orderId: widget.orderId);
      if (mounted && _dtExpiration.text.isEmpty) {
        _dtExpiration.text = isoDateToDisplay(iso);
      }
    } on Object {
      // Sugestão é opcional — o campo continua editável.
    }
  }

  Future<void> _pickPaymentType() async {
    final picked = await showSetesLookup<ServicePaymentTypeLookup>(
      context: context,
      title: 'lookup.paymentTypes'.tr(),
      filterHint: 'register.filterHint'.tr(),
      emptyText: 'register.emptyList'.tr(),
      // A API não filtra — projeção local: só habilitadas (enable='S').
      onSearch: (filter) async {
        final all = await widget.datasource.paymentTypes();
        final lower = filter.toLowerCase();
        return [
          for (final pt in all)
            if (pt.enable &&
                (lower.isEmpty ||
                    pt.description.toLowerCase().contains(lower)))
              pt,
        ];
      },
      itemId: (pt) => pt.id,
      itemLabel: (pt) => pt.description,
    );
    if (picked != null) {
      setState(() {
        _paymentTypeId          = picked.id;
        _paymentTypeDescription = picked.description;
      });
    }
  }

  String? _validateParcels(String? value) {
    final parcels = int.tryParse(value?.trim() ?? '');
    return (parcels == null || parcels < 1 || parcels > 99)
        ? 'forms.serviceOrder.parcelsInvalid'
        : null;
  }

  /// Vencimento é OBRIGATÓRIO na decisão do faturamento (vazio = inválido).
  String? _validateDtExpiration(String? value) =>
      displayDateToIso(value ?? '') == null ? 'register.invalidDate' : null;

  /// Valida via ponte — R3: UMA pendência por vez, na ORDEM dos campos,
  /// com foco no pendente (lookup de forma de pagamento sem foco/marca).
  Future<void> _confirm() async {
    final ok = await _firstPendingCheck(context, [
      if (!_useContractDue)
        _DialogCheck(
          validate: () => _paymentTypeId == null
              ? 'register.requiredField'
                  .tr(args: ['forms.serviceOrder.paymentType'.tr()])
              : null,
        ),
      // D30: no LOTE não há parcelas (cobrança recorrente = 1 parcela).
      if (!_isBatch)
        _DialogCheck(
          validate: () => _validateParcels(_parcels.text),
          focusNode: _parcelsFocus,
          fieldKey: _parcelsKey,
        ),
      if (!_useContractDue)
        _DialogCheck(
          validate: () => _validateDtExpiration(_dtExpiration.text),
          focusNode: _dtExpirationFocus,
          fieldKey: _dtExpirationKey,
        ),
    ]);
    if (!ok || !mounted) return;
    Navigator.of(context).pop(ServiceOrderInvoiceInput(
      // D13: vazio = "cada ordem no dia do seu contrato" (a API deriva).
      dtExpiration:  _useContractDue ? '' : displayDateToIso(_dtExpiration.text)!,
      // D14: 0 = "cada ordem com a forma do seu contrato" (não viaja no JSON).
      paymentTypeId: _useContractDue ? 0 : _paymentTypeId!,
      // D30 (Valdo 2026-09-19): cobrança recorrente é sempre 1 parcela; o
      // parcelamento é do faturamento individual da ordem.
      parcels:       _isBatch ? 1 : int.parse(_parcels.text.trim()),
    ));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: SetesText(_isBatch
            ? 'forms.serviceOrder.batchInvoiceTitle'
                .tr(args: ['${widget.batchCount}'])
            : 'forms.serviceOrder.generateInvoice'.tr()),
        // Grade responsiva (densidade, 2026-10-20): forma em meia linha,
        // parcelas e vencimento em um terço (faixa média, 640 px); o
        // interruptor do lote ocupa a linha inteira.
        content: SizedBox(
          width: 640,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SetesFormGrid(items: [
                if (!_useContractDue)
                  SetesFormGridItem(
                    size: SetesFieldSize.medium,
                    child: SetesLookupField(
                      label: 'forms.serviceOrder.paymentType'.tr(),
                      display: _paymentTypeDescription,
                      onSearch: _pickPaymentType,
                    ),
                  ),
                // D30: o campo de parcelas só existe no faturamento individual.
                if (!_isBatch)
                  SetesFormGridItem(
                    size: SetesFieldSize.small,
                    child: SetesTextField(
                      label: 'forms.serviceOrder.parcels'.tr(),
                      controller: _parcels,
                      focusNode: _parcelsFocus,
                      fieldKey: _parcelsKey,
                      keyboardType: TextInputType.number,
                      validator: (value) => _validateParcels(value)?.tr(),
                    ),
                  ),
                // D13: no LOTE o padrão é cada ordem vencer no dia do SEU
                // contrato; informar data é sobrepor isso para todas.
                if (_isBatch)
                  SetesFormGridItem(
                    size: SetesFieldSize.full,
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _dueFromContract,
                      onChanged: (v) => setState(() => _dueFromContract = v),
                      title:
                          SetesText('forms.serviceOrder.dueFromContract'.tr()),
                      subtitle: SetesText(
                          'forms.serviceOrder.dueFromContractHelp'.tr()),
                    ),
                  ),
                if (!_useContractDue)
                  SetesFormGridItem(
                    size: SetesFieldSize.small,
                    child: SetesTextField(
                      label: 'forms.serviceOrder.dtExpiration'.tr(),
                      hint: 'register.dateHint'.tr(),
                      controller: _dtExpiration,
                      focusNode: _dtExpirationFocus,
                      fieldKey: _dtExpirationKey,
                      validator: (value) => _validateDtExpiration(value)?.tr(),
                      onSubmitted: (_) => _confirm(),
                    ),
                  ),
              ]),
            ],
          ),
        ),
        actions: [
          SetesButton(
            label: 'register.cancel'.tr(),
            kind: SetesButtonKind.text,
            onPressed: () => Navigator.of(context).pop(),
          ),
          SetesButton(
            label: 'forms.serviceOrder.generateInvoice'.tr(),
            kind: SetesButtonKind.text,
            onPressed: _confirm,
          ),
        ],
      );
}

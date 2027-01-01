import 'dart:async';

import 'package:core/core.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../shared/fiscal/invoice_cancel_plan.dart';
import '../../../../shared/fiscal/invoice_cancel_saga.dart';
import '../../../../shared/fiscal/nfe_fiscal_cubit.dart' show isUnknownNfeOutcome;
import '../../../../shared/search/search_criterion.dart';
import '../../domain/entity/order_entity.dart';
import '../../domain/usecase/order_billing_invoice.dart';
import '../../domain/usecase/order_billing_validate.dart';
import '../../domain/usecase/order_delete.dart';
import '../../domain/usecase/order_get.dart';
import '../../domain/usecase/order_getlist.dart';
import '../../domain/usecase/order_item_delete.dart';
import '../../domain/usecase/order_item_save.dart';
import '../../domain/usecase/order_negotiation_get.dart';
import '../../domain/usecase/order_negotiation_save.dart';
import '../../domain/usecase/order_post.dart';
import '../../domain/usecase/order_return_open.dart';

part 'order_event.dart';
part 'order_state.dart';

/// Orquestra o Pedido de Venda/Conjugado — TELA DE PROCESSO (molde
/// service_orders): lista em abas Abertos × Faturados ↔ detalhe do
/// pedido. Toda operação (abrir, item, negociar, cancelar, faturar) chama
/// a API e RECARREGA — o totalizer, a base da negociação e o status vivem
/// no servidor. A NEGOCIAÇÃO (forma/prazo × parcelamento elaborado —
/// prompt_negociacao_pedido.md) é atributo do pedido: carregada junto com
/// o detalhe e recarregada a cada operação de item (a base muda).
/// Faturamento é duas chamadas (validate → invoice) ao módulo billing,
/// direto pela API (sem módulo billing próprio no app); entre as duas a
/// negociação é RELIDA para a página decidir se coleta cheques (D5).
/// Falhas carregam o [Failure] INTEIRO no one-shot (Framework de
/// Mensagens): a página entrega à PONTE, que deriva o canal.
/// O CANCELAMENTO DA NOTA (NFE.E1.P2) é a saga comum de `shared/fiscal`
/// ([InvoiceCancelSaga]): o bloc pede o plano, entrega à página e, com o
/// motivo, roda a saga — a NF-e e a NFS-e no fisco antes da nota no ERP. O
/// botão de UM documento do "No fisco" segue o mesmo caminho (plano, motivo)
/// e vai só ao fisco daquele documento.
class OrderBloc extends Bloc<OrderEvent, OrderState> {
  OrderBloc({
    required this.getlist,
    required this.get,
    required this.post,
    required this.delete,
    required this.itemSave,
    required this.itemDelete,
    required this.billingValidate,
    required this.billingInvoice,
    required this.cancelSaga,
    required this.returnOpen,
    required this.negotiationGet,
    required this.negotiationSave,
    required this.sortPreference,
  }) : super(const OrderListState(loading: true)) {
    on<OrderListRequested>(_onListRequested);
    on<OrderSortRequested>(_onSortRequested);
    on<OrderOpenRequested>(_onOpenRequested);
    on<OrderViewRequested>(_onViewRequested);
    on<OrderBackToListPressed>((event, emit) => _reloadList(emit));
    on<OrderCancelRequested>(_onCancelRequested);
    on<OrderItemSaveRequested>(_onItemSaveRequested);
    on<OrderItemRemoveRequested>(_onItemRemoveRequested);
    on<OrderBillingValidateRequested>(_onBillingValidateRequested);
    on<OrderBillingInvoiceRequested>(_onBillingInvoiceRequested);
    on<OrderReturnRequested>(_onReturnRequested);
    on<OrderInvoiceCancelPlanRequested>(_onInvoiceCancelPlanRequested);
    on<OrderInvoiceCancelRequested>(_onInvoiceCancelRequested);
    on<OrderAuthorityCancelPlanRequested>(_onAuthorityCancelPlanRequested);
    on<OrderAuthorityCancelRequested>(_onAuthorityCancelRequested);
    on<OrderNegotiationRequested>(_onNegotiationRequested);
    on<OrderNegotiationSaveRequested>(_onNegotiationSaveRequested);
  }

  final OrderGetlist getlist;
  final OrderGet get;
  final OrderPost post;
  final OrderDelete delete;
  final OrderItemSave itemSave;
  final OrderItemDelete itemDelete;
  final OrderBillingValidate billingValidate;
  final OrderBillingInvoiceUsecase billingInvoice;
  final InvoiceCancelSaga cancelSaga;
  final OrderReturnOpen returnOpen;
  final OrderNegotiationGet negotiationGet;
  final OrderNegotiationSave negotiationSave;
  final ListSortPreference sortPreference;

  /// Abertura de devolução em voo (guard de duplo-clique — R5 do gate).
  bool _returnOpening = false;

  /// Aba ativa ('A' abertos | 'F' faturados).
  String _status = 'A';

  /// O último pedido aplicado — recarga após operação devolve o usuário
  /// exatamente onde estava. Critérios (D-BA8) e ordem sobrevivem à volta do
  /// detalhe e à troca de aba: valem nas duas.
  ListRequest _request = const ListRequest();
  List<ListSortOption> _sortOptions = const [];

  /// A leitura da ordem gravada, uma por visita: a primeira carga já sai com
  /// ela, e o que for pedido nesse intervalo espera a mesma leitura.
  Future<void>? _opening;

  /// Número da última carga: resposta de uma anterior é descartada (duas
  /// trocas rápidas de direção não podem terminar na antiga).
  int _turn = 0;

  Future<void> _openWithSavedSort() => _opening ??= sortPreference
      .sortOf(ListSortKeys.orders)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  OrderListState _listState({
    List<OrderListItem> items = const [],
    bool loading = false,
    int? total,
  }) =>
      OrderListState(
        items: items,
        loading: loading,
        status: _status,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  /// Pedido aberto no detalhe — preserva o conteúdo nos re-emits de
  /// saving/falha sem nova consulta.
  OrderFull? _detail;

  /// Negociação do pedido do detalhe (null = leitura falhou/ainda não
  /// lida) — acompanha o [_detail] em todo re-emit.
  OrderNegotiation? _negotiation;

  /// Re-emite o detalhe corrente (com a negociação cacheada); nada se não
  /// há detalhe aberto.
  void _emitDetail(Emitter<OrderState> emit, {bool saving = false}) {
    final detail = _detail;
    if (detail == null) return;
    emit(OrderDetailState(
        order: detail,
        negotiation: _negotiation,
        saving: saving,
        fiscalEpoch: _fiscalEpoch));
  }

  Future<void> _reloadList(Emitter<OrderState> emit) async {
    _detail = null;
    _negotiation = null;
    final turn = ++_turn;
    emit(_listState(loading: true));
    final result = await getlist(_status, _request);
    if (turn != _turn) return;
    await result.fold(
      (failure) async {
        // Q-BA16 (a): critério recusado é descartado + aviso + recarga.
        final pruned = _request.criteria.withoutRejected(failure);
        if (pruned != null) {
          _request = _request.withCriteria(pruned).withPage(_request.page);
          emit(OrderActionFailure(searchCriterionRemoved(failure)));
          return _reloadList(emit);
        }
        emit(OrderActionFailure(failure));
        emit(_listState());
      },
      (paged) async {
        // Página esvaziou (ex.: faturamento tirou o último item da aba) →
        // recua para a última página existente em vez de lista vazia.
        if (paged.items.isEmpty && paged.total > 0 && paged.page > 1) {
          _request = _request.withPage(paged.pageCount);
          return _reloadList(emit);
        }
        _request = _request.withApplied(paged);
        _sortOptions = paged.sortOptions;
        emit(_listState(items: paged.items, total: paged.total));
      },
    );
  }

  /// Lê a negociação do pedido — falha vira one-shot (a seção mostra
  /// "recarregar") e devolve null; o detalhe segue utilizável.
  Future<OrderNegotiation?> _fetchNegotiation(
      int id, Emitter<OrderState> emit) async {
    final result = await negotiationGet(id);
    return result.fold(
      (failure) {
        emit(OrderActionFailure(failure));
        return null;
      },
      (negotiation) => negotiation,
    );
  }

  /// Recarrega o detalhe (o totalizer é recalculado no servidor a cada
  /// operação de item) E a negociação (a base do pedido muda junto).
  Future<void> _reloadDetail(int id, Emitter<OrderState> emit) async {
    final result = await get(id);
    await result.fold(
      (failure) async {
        emit(OrderActionFailure(failure));
        await _reloadList(emit);
      },
      (full) async {
        _detail = full;
        _negotiation = await _fetchNegotiation(full.id, emit);
        _emitDetail(emit);
      },
    );
  }

  Future<void> _onListRequested(
      OrderListRequested event, Emitter<OrderState> emit) async {
    final turn = ++_turn;
    _status = event.status ?? _status;
    // Troca de aba/filtro SEMPRE volta à página 1 (default do evento); só
    // a navegação da barra manda outra página.
    _request = ListRequest(
      filter: event.filter ?? _request.filter,
      page: event.page,
      pageSize: event.pageSize ?? _request.pageSize,
      criteria: event.criteria ?? _request.criteria,
      sort: _request.sort,
    );
    // a tela já mostra a aba e o filtro pedidos enquanto a preferência chega
    emit(_listState(loading: true));
    await _openWithSavedSort();
    if (turn != _turn) return;
    await _reloadList(emit);
  }

  /// Gravar não segura a tela, e a falha é silenciosa (a ordem segue valendo
  /// nesta visita).
  Future<void> _onSortRequested(
      OrderSortRequested event, Emitter<OrderState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.orders, event.sort));
    await _reloadList(emit);
  }

  Future<void> _onOpenRequested(
      OrderOpenRequested event, Emitter<OrderState> emit) async {
    _turn++;
    emit(_listState(loading: true));
    final result = await post(event.customerId, event.salesmanId);
    await result.fold(
      (failure) async {
        emit(OrderActionFailure(failure));
        await _reloadList(emit);
      },
      (id) async {
        emit(const OrderActionSuccess('forms.order.opened'));
        await _reloadDetail(id, emit);
      },
    );
  }

  Future<void> _onViewRequested(
      OrderViewRequested event, Emitter<OrderState> emit) async {
    _turn++;
    emit(_listState(loading: true));
    await _reloadDetail(event.id, emit);
  }

  Future<void> _onCancelRequested(
      OrderCancelRequested event, Emitter<OrderState> emit) async {
    _emitDetail(emit, saving: true);
    final result = await delete(event.id);
    await result.fold(
      (failure) async {
        emit(OrderActionFailure(failure));
        _emitDetail(emit);
      },
      (_) async {
        emit(const OrderActionSuccess('forms.order.canceled'));
        await _reloadList(emit);
      },
    );
  }

  Future<void> _onItemSaveRequested(
      OrderItemSaveRequested event, Emitter<OrderState> emit) async {
    _emitDetail(emit, saving: true);
    final result = await itemSave(event.orderId, event.itemId, event.input);
    await result.fold(
      (failure) async {
        emit(OrderActionFailure(failure));
        _emitDetail(emit);
      },
      (_) async {
        emit(const OrderActionSuccess('register.saved'));
        await _reloadDetail(event.orderId, emit);
      },
    );
  }

  Future<void> _onItemRemoveRequested(
      OrderItemRemoveRequested event, Emitter<OrderState> emit) async {
    _emitDetail(emit, saving: true);
    final result = await itemDelete(event.orderId, event.itemId);
    await result.fold(
      (failure) async {
        emit(OrderActionFailure(failure));
        _emitDetail(emit);
      },
      (_) async {
        emit(const OrderActionSuccess('register.deleted'));
        await _reloadDetail(event.orderId, emit);
      },
    );
  }

  /// Validate → sem issues, RELÊ a negociação (nunca a grade velha) e
  /// entrega as duas coisas à página, que decide se coleta cheques (D5)
  /// antes do invoice. Com issues, só o resultado (dialog de pendências).
  Future<void> _onBillingValidateRequested(
      OrderBillingValidateRequested event, Emitter<OrderState> emit) async {
    _emitDetail(emit, saving: true);
    final result = await billingValidate(event.orderId);
    await result.fold(
      (failure) async {
        emit(OrderActionFailure(failure));
        _emitDetail(emit);
      },
      (validation) async {
        if (!validation.canInvoice) {
          emit(OrderBillingValidated(validation));
          _emitDetail(emit);
          return;
        }
        final negotiation = await _fetchNegotiation(event.orderId, emit);
        if (negotiation == null) {
          // Sem a negociação fresca não dá pra saber se há cheque — não
          // fatura (a falha já foi emitida).
          _emitDetail(emit);
          return;
        }
        _negotiation = negotiation;
        emit(OrderBillingValidated(validation, negotiation: negotiation));
        _emitDetail(emit);
      },
    );
  }

  Future<void> _onBillingInvoiceRequested(
      OrderBillingInvoiceRequested event, Emitter<OrderState> emit) async {
    _emitDetail(emit, saving: true);
    final result = await billingInvoice(event.orderId, checks: event.checks);
    await result.fold(
      (failure) async {
        // One-shot PRÓPRIO do invoice: leva os cheques enviados para a
        // página reabrir o dialog em CHECK_SUM_MISMATCH/CHECK_REQUIRED.
        emit(OrderBillingInvoiceFailure(failure, checks: event.checks));
        _emitDetail(emit);
      },
      (invoiceResult) async {
        emit(OrderBillingInvoiced(invoiceResult));
        // Fluxo do processo: o pedido faturado aparece na aba Faturados —
        // troca de aba SEMPRE volta à página 1.
        _status = 'F';
        _request = _request.withPage(1);
        await _reloadList(emit);
      },
    );
  }

  /// Ação "Devolver" do pedido FATURADO: abre a devolução na API e emite o
  /// one-shot [OrderReturnOpened] — quem navega para o módulo
  /// order_returns é a página (módulo nunca importa módulo).
  Future<void> _onReturnRequested(
      OrderReturnRequested event, Emitter<OrderState> emit) async {
    // R5 do gate socrático 2026-08-24: duplo-clique enfileira 2 eventos
    // antes do rebuild desabilitar o botão — o guard mata o segundo (duas
    // devoluções nasceriam com o saldo cheio; acidente ≠ irmã intencional).
    if (_returnOpening) return;
    _returnOpening = true;
    _emitDetail(emit, saving: true);
    final result = await returnOpen(event.orderId);
    _returnOpening = false;
    await result.fold(
      (failure) async {
        emit(OrderActionFailure(failure));
        _emitDetail(emit);
      },
      (returnId) async {
        emit(OrderReturnOpened(returnId));
        _emitDetail(emit);
      },
    );
  }

  /// 1º passo de todo cancelamento da nota (NFE.E1.P2; D-F140): o PLANO do
  /// setes-api → one-shot [OrderInvoiceCancelPlanReady]; a página decide o
  /// próximo passo só por ele. Só lê.
  Future<void> _onInvoiceCancelPlanRequested(
          OrderInvoiceCancelPlanRequested event, Emitter<OrderState> emit) =>
      _readCancelPlan(
          event.orderId,
          emit,
          (plan, number) =>
              OrderInvoiceCancelPlanReady(plan, documentNumber: number));

  /// O botão de UM documento ("Cancelar NF-e no fisco" / "Cancelar NFS-e no
  /// fisco" — Q-NFE-P2-2) começa pelo MESMO plano (D-F29: com algo impedindo o
  /// cancelamento da nota, o fisco cancelaria e a nota ficaria) → one-shot
  /// [OrderAuthorityCancelPlanReady], com o ramo do botão. Só lê.
  Future<void> _onAuthorityCancelPlanRequested(
          OrderAuthorityCancelPlanRequested event, Emitter<OrderState> emit) =>
      _readCancelPlan(
          event.orderId,
          emit,
          (plan, number) => OrderAuthorityCancelPlanReady(plan,
              branch: event.branch, documentNumber: number));

  /// Lê o PLANO do cancelamento da nota e entrega o one-shot de [ready] (com o
  /// plano e o número do pedido). Falha (403 sem CANCELAR, 409 não faturado,
  /// 503 voz do fisco indisponível) vai à ponte. O plano só abre sobre o
  /// detalhe que o pediu: com a tela em outro lugar, some sem aviso.
  Future<void> _readCancelPlan(
      int orderId,
      Emitter<OrderState> emit,
      OrderState Function(InvoiceCancelPlan plan, String documentNumber)
          ready) async {
    if (_invoiceCancelling || _detail?.id != orderId) return;
    _invoiceCancelling = true; // duplo-clique: um plano, um diálogo
    try {
      _emitDetail(emit, saving: true);
      final result = await cancelSaga.plan(orderId);
      final detail = _detail;
      if (detail == null || detail.id != orderId) return;
      result.fold(
        (failure) => emit(OrderActionFailure(failure)),
        (plan) => emit(ready(plan, '${detail.number ?? detail.id}')),
      );
      _emitDetail(emit);
    } finally {
      _invoiceCancelling = false;
    }
  }

  /// 2º passo: a SAGA comum ([InvoiceCancelSaga] — D-NE22, D-F139): o fisco de
  /// cada ramo que segurava a nota, a NF-e antes da NFS-e, e por fim a nota no
  /// ERP. Trava de duplo-clique compartilhada com o pedido do plano. Depois de
  /// tudo o pedido é RELIDO e os painéis do "No fisco" releem
  /// ([OrderDetailState.fiscalEpoch]) — o app não guarda o que a saga fez.
  Future<void> _onInvoiceCancelRequested(
      OrderInvoiceCancelRequested event, Emitter<OrderState> emit) async {
    if (_invoiceCancelling) return; // duplo-clique (mesmo guard da devolução)
    _invoiceCancelling = true;
    try {
      // trava os botões só do detalhe DESTE pedido (a tela pode ter saído)
      if (_detail?.id == event.orderId) _emitDetail(emit, saving: true);
      final result = await cancelSaga(event.orderId, event.reason,
          standing: event.standing);
      _fiscalEpoch++;
      await result.fold(
        (stopped) => _onInvoiceCancelStopped(event.orderId, stopped, emit),
        (outcome) => _onInvoiceCancelDone(event.orderId, outcome, emit),
      );
    } finally {
      _invoiceCancelling = false;
    }
  }

  /// O botão de UM documento, com o motivo (Q-NFE-P2-2): SÓ o fisco do ramo
  /// (saga comum, `atAuthority` — o plano é relido antes, D-F149), sem o
  /// cancelamento local: a nota fica para o "Aplicar o cancelamento na nota".
  /// A ordem entre os dois botões é livre (Q-NFE-P2-5). A mesma trava de
  /// duplo-clique do "Cancelar nota"; depois o detalhe é RELIDO e os painéis
  /// releem a voz — a pendência ("o fisco cancelou e a nota não") vem deles.
  Future<void> _onAuthorityCancelRequested(
      OrderAuthorityCancelRequested event, Emitter<OrderState> emit) async {
    if (_invoiceCancelling) return;
    _invoiceCancelling = true;
    try {
      if (_detail?.id == event.orderId) _emitDetail(emit, saving: true);
      final result = await cancelSaga.atAuthority(
          event.orderId, event.reason, event.branch,
          standing: event.standing);
      _fiscalEpoch++;
      await result.fold(
        // parou no plano relido ou no fisco: os avisos do "Cancelar nota"
        (stopped) => _onInvoiceCancelStopped(event.orderId, stopped, emit),
        (cancelled) async {
          // o fisco cancelou o documento e a nota segue de pé: diz o próximo
          // passo, com os avisos de prazo do fisco numa linha abaixo
          emit(OrderFiscalNotice(
              cancelled.branch == InvoiceBranch.merchandise
                  ? 'forms.fiscal.nfeCancelledApplyLocal'
                  : 'forms.fiscal.nfseCancelledApplyLocal',
              detail: cancelled.warnings.isEmpty
                  ? null
                  : cancelled.warnings.join('\n')));
          _emitAuthorityIncidents([cancelled], emit);
          if (_detail?.id == event.orderId) {
            await _reloadDetail(event.orderId, emit);
          }
        },
      );
    } finally {
      _invoiceCancelling = false;
    }
  }

  /// A nota foi cancelada. O destino vem do pedido RELIDO, nunca de uma aba
  /// fixa: sem registro fiscal o pedido volta a aberto (aba Abertos — D5;
  /// troca de aba volta à página 1); com registro fiscal a nota fica (evento
  /// C), o pedido fica cancelado e a tela segue no detalhe relido.
  Future<void> _onInvoiceCancelDone(int orderId, InvoiceCancelOutcome outcome,
      Emitter<OrderState> emit) async {
    final full = (await get(orderId)).fold((_) => null, (full) => full);
    emit(OrderInvoiceCancelled(outcome.result, orderStatus: full?.status));
    _emitAuthorityIncidents(outcome.authority, emit);
    final warnings = [for (final a in outcome.authority) ...a.warnings];
    if (warnings.isNotEmpty) emit(OrderFiscalWarnings(warnings));
    if (full == null) {
      // a releitura falhou: a lista da aba corrente diz onde o pedido está
      await _reloadList(emit);
    } else if (full.isOpen) {
      _status = 'A';
      _request = _request.withPage(1);
      await _reloadList(emit);
    } else if (_detail?.id == orderId) {
      _detail = full;
      _negotiation = await _fetchNegotiation(full.id, emit);
      _emitDetail(emit);
    }
  }

  /// A saga parou: diz ONDE, pelo estágio, e relê o detalhe. O que esta
  /// execução já cancelou no fisco ([InvoiceCancelFailure.authority]) vira o
  /// aviso do cancelamento pela metade — a cadeia vai à NF-e antes da NFS-e,
  /// então "algo já cancelado" antes do passo da nota é a NF-e cancelada e a
  /// NFS-e de pé. A retomada é por derivação: o plano relido no próximo
  /// "Cancelar nota" traz só o que restou.
  Future<void> _onInvoiceCancelStopped(int orderId,
      InvoiceCancelFailure stopped, Emitter<OrderState> emit) async {
    final failure = stopped.failure;
    final halfway = stopped.authority.isNotEmpty;
    switch (stopped.stage) {
      case InvoiceCancelStage.plan:
        // D-F149: o plano relido não deixa ir — nada foi feito NAQUELE documento
        if (failure.code == FiscalCodes.cancelPlanChanged) {
          emit(const OrderFiscalNotice(
              'forms.serviceOrder.fiscalSituationChanged'));
        } else {
          emit(OrderActionFailure(failure));
        }
        if (halfway) {
          emit(const OrderFiscalNotice('forms.order.cancelHalfwayNfseStands'));
        }
      case InvoiceCancelStage.authority:
        // desfecho desconhecido nunca é "não aconteceu" (D-F139): a mesma
        // régua do "No fisco" — manda consultar, com a frase da API
        final unknown = isUnknownNfeOutcome(failure);
        if (unknown) {
          emit(OrderFiscalNotice('forms.fiscal.nfeOutcomeUnknown',
              detail: failure.message));
        } else {
          emit(OrderActionFailure(failure));
        }
        if (halfway) {
          // sem resposta conclusiva ninguém sabe se a NFS-e continua autorizada
          emit(OrderFiscalNotice(unknown
              ? 'forms.order.cancelHalfwayNfseUnknown'
              : 'forms.order.cancelHalfwayNfseStands'));
        }
      case InvoiceCancelStage.invoice:
        if (failure.code == FiscalCodes.invoiceNotCancellable) {
          // a situação mudou (outra aba já cancelou a nota): diz e relê —
          // ANTES de qualquer "o fisco já cancelou" (com o fisco e a nota já
          // cancelados, "aplicar na nota" diria o contrário)
          emit(OrderFiscalNotice('forms.serviceOrder.fiscalSituationChanged',
              detail: failure.message));
        } else {
          emit(OrderInvoiceCancelFailure(failure));
          // só com recusa conclusiva: sem resposta do setes-api ninguém sabe
          // se a nota ficou — o detalhe relido e os painéis dizem
          if (halfway && !isUnknownNfeOutcome(failure)) {
            emit(const OrderFiscalNotice(
                'forms.order.cancelAuthorityDoneInvoiceStands'));
          }
        }
    }
    _emitAuthorityIncidents(stopped.authority, emit);
    // relê só se a tela ainda mostra ESTE pedido (o aviso já foi dado)
    if (_detail?.id == orderId) await _reloadDetail(orderId, emit);
  }

  /// A pendência que a API do fisco registrou junto com um cancelamento
  /// ACEITO (na nfe-api, `file-conflict`): o cancelamento vale, mas alguém
  /// precisa atender — vai no aviso em todo desfecho.
  void _emitAuthorityIncidents(
      List<InvoiceAuthorityCancelled> authority, Emitter<OrderState> emit) {
    for (final cancelled in authority) {
      final incident = cancelled.incident;
      if (incident != null && incident.isNotEmpty) {
        emit(OrderFiscalNotice('forms.fiscal.nfeIncident', detail: incident));
      }
    }
  }

  /// Plano ou saga do cancelamento da nota em voo (guard de duplo-clique).
  bool _invoiceCancelling = false;

  /// Conta as execuções do cancelamento — o sinal de recarga dos painéis do
  /// "No fisco" ([OrderDetailState.fiscalEpoch]).
  int _fiscalEpoch = 0;

  /// "Recarregar negociação" explícito (a carga normal vem com o detalhe).
  Future<void> _onNegotiationRequested(
      OrderNegotiationRequested event, Emitter<OrderState> emit) async {
    if (_detail == null || _detail!.id != event.orderId) return;
    _emitDetail(emit, saving: true);
    final negotiation = await _fetchNegotiation(event.orderId, emit);
    if (negotiation != null) _negotiation = negotiation;
    _emitDetail(emit);
  }

  /// PUT da negociação — sucesso substitui a negociação cacheada pela
  /// RECOMPOSTA da API (mode/preview/base atualizados) e avisa por
  /// SnackBar; falha vai no one-shot próprio para a seção ancorar o campo.
  Future<void> _onNegotiationSaveRequested(
      OrderNegotiationSaveRequested event, Emitter<OrderState> emit) async {
    _emitDetail(emit, saving: true);
    final result = await negotiationSave(event.orderId, event.input);
    await result.fold(
      (failure) async {
        emit(OrderNegotiationFailure(failure));
        _emitDetail(emit);
      },
      (negotiation) async {
        _negotiation = negotiation;
        emit(OrderActionSuccess(event.input.isElaborated
            ? 'forms.order.negotiationSavedElaborated'
            : 'forms.order.negotiationSaved'));
        _emitDetail(emit);
      },
    );
  }
}

part of 'order_bloc.dart';

sealed class OrderState extends Equatable {
  const OrderState();

  @override
  List<Object?> get props => [];
}

/// Modo lista (buildável) — a aba ativa vem em [status] ('A'|'F').
/// Paginação: além dos itens da página, o estado carrega o pedido corrente
/// + metadados — a página monta a RegisterPagingBar no rodapé.
class OrderListState extends OrderState {
  const OrderListState({
    this.items = const [],
    this.loading = false,
    this.status = 'A',
    this.request = const ListRequest(),
    this.sortOptions = const [],
    this.total,
  });

  final List<OrderListItem> items;
  final bool loading;
  final String status;

  /// O pedido corrente do bloc: filtro, página, critérios e ordem.
  final ListRequest request;

  /// Os campos de ordenação que a API ofereceu — vão em TODA emissão, para o
  /// "Ordenar por" não sumir (nem perder o foco) enquanto a lista recarrega.
  final List<ListSortOption> sortOptions;

  /// null até a resposta da API (barra só aparece com metadados).
  final int? total;

  @override
  List<Object?> get props =>
      [items, loading, status, request, sortOptions, total];
}

/// Modo detalhe do pedido (buildável). [saving] desabilita as ações
/// enquanto uma operação (item/cancelar/negociar/faturar) está em
/// andamento. [negotiation] é carregada JUNTO com o detalhe (GET
/// /:id/negotiation) — null = a leitura falhou (a seção oferece
/// "recarregar"); recarregada a cada operação de item (a base muda).
class OrderDetailState extends OrderState {
  const OrderDetailState({
    required this.order,
    this.negotiation,
    this.saving = false,
    this.fiscalEpoch = 0,
  });

  final OrderFull order;
  final OrderNegotiation? negotiation;
  final bool saving;

  /// Sinal de recarga do "No fisco" (NFE.E1.P2): muda a cada execução do
  /// cancelamento — os painéis da NF-e e da NFS-e RELEEM a voz do servidor
  /// (o app nunca guarda o que a saga fez — D-F28).
  final int fiscalEpoch;

  @override
  List<Object?> get props => [order, negotiation, saving, fiscalEpoch];
}

/// Efeito one-shot para SnackBar de sucesso (listener-only). [args]
/// alimenta placeholders da chave.
class OrderActionSuccess extends OrderState {
  const OrderActionSuccess(this.messageKey, {this.args = const []});

  /// Chave i18n — a página traduz.
  final String messageKey;
  final List<String> args;

  @override
  List<Object?> get props => [messageKey, args];
}

/// Efeito one-shot de falha (listener-only, não buildável). Carrega o
/// [Failure] INTEIRO — a ponte deriva a natureza; os 409/400 de negócio
/// (SALESMAN_REQUIRED, ORDER_INVOICED) viram dialog de validação com a
/// mensagem da API.
class OrderActionFailure extends OrderState {
  const OrderActionFailure(this.failure);
  final Failure failure;

  @override
  List<Object?> get props => [failure];
}

/// Resultado do POST /api/billing/validate (one-shot) — a página decide:
/// issues presentes abrem o dialog de pendências; issues vazio → se
/// alguma parcela da [negotiation] (RELIDA após a validação — nunca a
/// grade velha) é cheque, abre o dialog de cheques (D5) e só então
/// dispara o invoice com `checks`; senão dispara o invoice direto.
class OrderBillingValidated extends OrderState {
  const OrderBillingValidated(this.result, {this.negotiation});
  final OrderBillingValidation result;

  /// null quando há issues (não foi relida) — o fluxo não fatura.
  final OrderNegotiation? negotiation;

  @override
  List<Object?> get props => [result, negotiation];
}

/// Falha do POST /api/billing/invoice (one-shot). Carrega os [checks]
/// enviados: em 422 CHECK_SUM_MISMATCH/CHECK_REQUIRED a página mostra a
/// mensagem da API e REABRE o dialog com os cheques digitados (a 1ª
/// parcela pode absorver a diferença de impostos da nota — D7).
class OrderBillingInvoiceFailure extends OrderState {
  const OrderBillingInvoiceFailure(this.failure, {this.checks = const []});
  final Failure failure;
  final List<OrderParcelChecksInput> checks;

  @override
  List<Object?> get props => [failure, checks];
}

/// Falha do PUT /:id/negotiation (one-shot) — a seção de negociação ancora
/// o `fields[]` (deadline / paymentTypeId / installments[.i.campo]) no
/// campo certo; sem fields[] cai na ponte genérica.
class OrderNegotiationFailure extends OrderState {
  const OrderNegotiationFailure(this.failure);
  final Failure failure;

  @override
  List<Object?> get props => [failure];
}

/// Faturamento concluído (one-shot) — a página mostra o nº da fatura e a
/// lista recarrega na aba Faturados.
class OrderBillingInvoiced extends OrderState {
  const OrderBillingInvoiced(this.result);
  final OrderBillingInvoice result;

  @override
  List<Object?> get props => [result];
}

/// Devolução aberta a partir do pedido faturado (one-shot) — a página
/// navega para o módulo order_returns, onde a devolução recém-criada
/// aparece no topo da aba Abertas.
class OrderReturnOpened extends OrderState {
  const OrderReturnOpened(this.returnId);
  final int returnId;

  @override
  List<Object?> get props => [returnId];
}

/// One-shot: o PLANO do cancelamento da nota (D-F140) — a página decide o
/// próximo passo só por ele ([InvoiceCancelPlan.cancelStep]).
/// [documentNumber] = o número do pedido que o pediu (título do diálogo do
/// motivo; o número da NOTA vem no plano e pode faltar — D-NE257).
class OrderInvoiceCancelPlanReady extends OrderState {
  const OrderInvoiceCancelPlanReady(this.plan, {required this.documentNumber});
  final InvoiceCancelPlan plan;
  final String documentNumber;

  @override
  List<Object?> get props => [plan, documentNumber];
}

/// One-shot: o PLANO lido para o botão de UM documento ("Cancelar NF-e no
/// fisco" / "Cancelar NFS-e no fisco" — Q-NFE-P2-2). A página decide o
/// próximo passo só por ele ([InvoiceCancelPlan.authorityStep]); [branch] = o
/// documento do botão; [documentNumber] = o número do pedido (título do
/// diálogo do motivo).
class OrderAuthorityCancelPlanReady extends OrderState {
  const OrderAuthorityCancelPlanReady(this.plan, {required this.branch, required this.documentNumber});
  final InvoiceCancelPlan plan;
  final InvoiceBranch branch;
  final String documentNumber;

  @override
  List<Object?> get props => [plan, branch, documentNumber];
}

/// One-shot: nota cancelada. O destino vem do pedido RELIDO, nunca de uma aba
/// fixa: [orderStatus] 'A' = o pedido voltou a aberto (a lista volta em
/// Abertos — D5); 'C' = a nota tem registro fiscal, fica (evento C) e o pedido
/// fica cancelado (a tela segue no detalhe relido); null = a releitura falhou.
class OrderInvoiceCancelled extends OrderState {
  const OrderInvoiceCancelled(this.result, {this.orderStatus});
  final OrderBillingCancel result;
  final String? orderStatus;

  /// A chave do aviso de sucesso (o número da nota é o argumento).
  String get messageKey => switch (orderStatus) {
        'A' => 'forms.order.invoiceCancelled',
        'C' => 'forms.order.invoiceCancelledOrderCancelled',
        _ => 'forms.serviceOrder.invoiceCancelled',
      };

  @override
  List<Object?> get props => [result, orderStatus];
}

/// One-shot: a nota NÃO foi cancelada no setes-api — 409
/// INVOICE_CANCEL_BLOCKED traz fields[] tipado (o que resolver antes); demais
/// falhas, mensagem da API.
class OrderInvoiceCancelFailure extends OrderState {
  const OrderInvoiceCancelFailure(this.failure);
  final Failure failure;

  @override
  List<Object?> get props => [failure];
}

/// One-shot: AVISO do cancelamento (dialog informativo, nunca falha): a
/// situação mudou, o fisco não deu resposta conclusiva, o cancelamento ficou
/// pela metade, ou o documento foi cancelado no fisco e falta a nota (o botão
/// de um documento). [messageKey] é chave i18n; [detail] é a frase do servidor
/// (ou chave `core.errors.*`), numa linha abaixo.
class OrderFiscalNotice extends OrderState {
  const OrderFiscalNotice(this.messageKey, {this.detail});
  final String messageKey;
  final String? detail;

  @override
  List<Object?> get props => [messageKey, detail];
}

/// One-shot: avisos NÃO bloqueantes do fisco sobre o que foi cancelado (prazo
/// vencido) — frases do servidor, uma por linha.
class OrderFiscalWarnings extends OrderState {
  const OrderFiscalWarnings(this.warnings);
  final List<String> warnings;

  @override
  List<Object?> get props => [warnings];
}

part of 'order_bloc.dart';

sealed class OrderEvent extends Equatable {
  const OrderEvent();

  @override
  List<Object?> get props => [];
}

/// Carrega a lista da aba [status] ('A' abertos | 'F' faturados) com o
/// [filter] de nome de cliente. Paginação: [page] navega (troca de
/// aba/filtro novo SEMPRE volta à página 1 — o default); [pageSize] null
/// mantém o tamanho corrente.
class OrderListRequested extends OrderEvent {
  const OrderListRequested({
    this.status,
    this.filter,
    this.page = 1,
    this.pageSize,
    this.criteria,
  });

  /// null = mantém a aba atual do bloc.
  final String? status;

  /// null = mantém o filtro atual do bloc.
  final String? filter;

  final int page;
  final int? pageSize;

  /// Pesquisa avançada (D-BA6/D-BA8): null MANTÉM os critérios correntes.
  final SearchCriteriaValues? criteria;

  @override
  List<Object?> get props => [status, filter, page, pageSize, criteria];
}

/// O usuário escolheu a ordem da lista (PAG.E2; null = ordem padrão): volta à
/// página 1, mantém aba, filtro e critérios, vale nas duas abas e fica
/// gravada para ele.
class OrderSortRequested extends OrderEvent {
  const OrderSortRequested(this.sort);

  final ListSort? sort;

  @override
  List<Object?> get props => [sort];
}

/// FAB "Novo pedido": POST com cliente (obrigatório) e vendedor (opcional
/// — 400 SALESMAN_REQUIRED vira dialog de validação, via one-shot).
class OrderOpenRequested extends OrderEvent {
  const OrderOpenRequested({required this.customerId, this.salesmanId});

  final int customerId;
  final int? salesmanId;

  @override
  List<Object?> get props => [customerId, salesmanId];
}

/// Tap na linha: carrega o pedido completo (GET /:id) e abre o detalhe.
class OrderViewRequested extends OrderEvent {
  const OrderViewRequested(this.id);
  final int id;

  @override
  List<Object?> get props => [id];
}

/// Volta do detalhe para a lista (recarrega a aba atual).
class OrderBackToListPressed extends OrderEvent {
  const OrderBackToListPressed();
}

/// Cancela o pedido ABERTO (confirmação já feita pela página).
class OrderCancelRequested extends OrderEvent {
  const OrderCancelRequested(this.id);
  final int id;

  @override
  List<Object?> get props => [id];
}

/// Inclui ([itemId] null) ou altera um item — o detalhe é recarregado (o
/// totalizer é recalculado no servidor).
class OrderItemSaveRequested extends OrderEvent {
  const OrderItemSaveRequested({
    required this.orderId,
    this.itemId,
    required this.input,
  });

  final int orderId;
  final int? itemId;
  final OrderItemInput input;

  @override
  List<Object?> get props => [orderId, itemId, input];
}

/// Remove um item do pedido aberto (confirmação já feita pela página).
class OrderItemRemoveRequested extends OrderEvent {
  const OrderItemRemoveRequested({required this.orderId, required this.itemId});

  final int orderId;
  final int itemId;

  @override
  List<Object?> get props => [orderId, itemId];
}

/// Botão "Validar e Faturar" — dispara validate; issues não vazio abre o
/// dialog de pendências (one-shot); issues vazio dispara invoice em
/// seguida (evento próprio, disparado pela página ao ver o resultado).
class OrderBillingValidateRequested extends OrderEvent {
  const OrderBillingValidateRequested(this.orderId);
  final int orderId;

  @override
  List<Object?> get props => [orderId];
}

/// Fatura o pedido — só disparado pela página depois de um validate sem
/// issues; sucesso volta pra lista na aba Faturados. [checks] = cheques
/// por parcela coletados no dialog (D5) — vazio quando nenhuma parcela da
/// negociação é cheque (fluxo inalterado).
class OrderBillingInvoiceRequested extends OrderEvent {
  const OrderBillingInvoiceRequested(this.orderId, {this.checks = const []});
  final int orderId;
  final List<OrderParcelChecksInput> checks;

  @override
  List<Object?> get props => [orderId, checks];
}

/// Relê a negociação do pedido aberto no detalhe (GET /:id/negotiation) —
/// a carga normal acontece junto com o detalhe; este evento é o
/// "recarregar" explícito (ex.: quando a 1ª leitura falhou).
class OrderNegotiationRequested extends OrderEvent {
  const OrderNegotiationRequested(this.orderId);
  final int orderId;

  @override
  List<Object?> get props => [orderId];
}

/// Grava a negociação (PUT /:id/negotiation): [input] com `installments`
/// = via ELABORADA; sem = via SIMPLES / "voltar ao prazo". Sucesso =
/// SnackBar + detalhe com a negociação recomposta; falha = one-shot
/// [OrderNegotiationFailure] (a seção ancora o campo do fields[]).
class OrderNegotiationSaveRequested extends OrderEvent {
  const OrderNegotiationSaveRequested({
    required this.orderId,
    required this.input,
  });

  final int orderId;
  final OrderNegotiationInput input;

  @override
  List<Object?> get props => [orderId, input];
}

/// Botão "Devolver" no detalhe do pedido FATURADO: abre a devolução
/// (POST /api/order-returns) — sucesso navega para o módulo order_returns
/// (one-shot [OrderReturnOpened]); 422 de negócio vira dialog com a
/// mensagem da API.
class OrderReturnRequested extends OrderEvent {
  const OrderReturnRequested(this.orderId);
  final int orderId;

  @override
  List<Object?> get props => [orderId];
}

/// 1º passo de todo cancelamento da nota do pedido FATURADO (NFE.E1.P2;
/// D-F140): o clique em "Cancelar nota" ou em "Aplicar o cancelamento na
/// nota" pede o PLANO ao setes-api — one-shot [OrderInvoiceCancelPlanReady];
/// a página decide o próximo passo só por ele. Só lê: nada é cancelado.
class OrderInvoiceCancelPlanRequested extends OrderEvent {
  const OrderInvoiceCancelPlanRequested(this.orderId);
  final int orderId;

  @override
  List<Object?> get props => [orderId];
}

/// 2º passo: o humano confirmou e deu o motivo (D13) — roda a saga comum
/// (`shared/fiscal`): o fisco de cada ramo de [standing], a NF-e antes da
/// NFS-e, e por fim a nota. [standing] = os ramos que o plano LIDO PELA TELA
/// dizia que seguravam a nota (vazio = só o cancelamento local). Sucesso =
/// one-shot [OrderInvoiceCancelled]; onde parou, o aviso ou a falha do passo.
class OrderInvoiceCancelRequested extends OrderEvent {
  const OrderInvoiceCancelRequested({required this.orderId, required this.reason, required this.standing});
  final int orderId;
  final String reason;
  final Set<InvoiceBranch> standing;

  @override
  List<Object?> get props => [orderId, reason, standing];
}

/// O botão de UM documento no "No fisco" do pedido FATURADO ("Cancelar NF-e
/// no fisco" / "Cancelar NFS-e no fisco" — NFE.E1.P2, Q-NFE-P2-2): também
/// começa pelo PLANO do setes-api (D-F29: com algo impedindo o cancelamento
/// da nota, o fisco cancelaria e a nota ficaria) — one-shot
/// [OrderAuthorityCancelPlanReady]. Só lê: nada é cancelado.
class OrderAuthorityCancelPlanRequested extends OrderEvent {
  const OrderAuthorityCancelPlanRequested(this.orderId, this.branch);
  final int orderId;

  /// O ramo da nota cujo documento o botão cancela no fisco.
  final InvoiceBranch branch;

  @override
  List<Object?> get props => [orderId, branch];
}

/// O humano deu o motivo no botão de um documento: SÓ o fisco do [branch]
/// (saga comum, `atAuthority`), sem o cancelamento local — a nota fica para o
/// "Aplicar o cancelamento na nota". [standing] = os ramos que o plano LIDO
/// PELA TELA dizia que seguravam a nota (vazio quando nenhuma nota autorizada
/// vira barreira — homologação, Q-CA5b). A ordem entre os dois botões é livre
/// (Q-NFE-P2-5).
class OrderAuthorityCancelRequested extends OrderEvent {
  const OrderAuthorityCancelRequested(
      {required this.orderId, required this.reason, required this.branch, required this.standing});
  final int orderId;
  final String reason;
  final InvoiceBranch branch;
  final Set<InvoiceBranch> standing;

  @override
  List<Object?> get props => [orderId, reason, branch, standing];
}

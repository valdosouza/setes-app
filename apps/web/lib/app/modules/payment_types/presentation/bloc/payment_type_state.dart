part of 'payment_type_bloc.dart';

sealed class PaymentTypeState extends Equatable {
  const PaymentTypeState();

  @override
  List<Object?> get props => [];
}

/// Modo lista (buildável) — formas VINCULADAS à institution. Paginação D3:
/// além dos itens da página, o estado carrega o pedido corrente + metadados —
/// a página monta a barra da fábrica e reenvia o filtro ao navegar.
class PaymentTypeListState extends PaymentTypeState {
  const PaymentTypeListState({
    this.items = const [],
    this.loading = false,
    this.request = const ListRequest(),
    this.sortOptions = const [],
    this.total,
  });

  final List<LinkedPaymentType> items;
  final bool loading;

  /// O pedido corrente do bloc: filtro, página, critérios e ordem (o mesmo
  /// usado na recarga pós-salvar/excluir).
  final ListRequest request;

  /// Os campos de ordenação que a API ofereceu — vão em TODA emissão, para o
  /// "Ordenar por" não sumir (nem perder o foco) enquanto a lista recarrega.
  final List<ListSortOption> sortOptions;

  /// null até a resposta da API (barra só aparece com metadados).
  final int? total;

  @override
  List<Object?> get props => [items, loading, request, sortOptions, total];
}

/// Modo formulário (buildável). [editing] null = novo vínculo.
class PaymentTypeFormState extends PaymentTypeState {
  const PaymentTypeFormState({this.editing, this.saving = false});
  final LinkedPaymentType? editing;
  final bool saving;

  @override
  List<Object?> get props => [editing, saving];
}

/// Efeito one-shot de sucesso (listener-only, não buildável) — a página
/// entrega à ponte (showSuccessFeedback → SnackBar, R1).
class PaymentTypeActionSuccess extends PaymentTypeState {
  const PaymentTypeActionSuccess(this.messageKey);

  /// Chave i18n — a ponte traduz.
  final String messageKey;

  @override
  List<Object?> get props => [messageKey];
}

/// Efeito one-shot de falha (listener-only, não buildável). Carrega o
/// [Failure] INTEIRO: a ponte deriva a natureza (validation × erro técnico
/// com supportRef — R7) e o fields[] ancora no campo do formulário.
class PaymentTypeActionFailure extends PaymentTypeState {
  const PaymentTypeActionFailure(this.failure);
  final Failure failure;

  @override
  List<Object?> get props => [failure];
}

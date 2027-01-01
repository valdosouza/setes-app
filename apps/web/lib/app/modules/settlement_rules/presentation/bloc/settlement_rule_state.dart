part of 'settlement_rule_bloc.dart';

sealed class SettlementRuleState extends Equatable {
  const SettlementRuleState();

  @override
  List<Object?> get props => [];
}

/// Modo lista (buildável) — regras de recebimento da institution. Além dos
/// itens da página, o estado carrega o pedido corrente + metadados — a
/// página monta a barra de paginação da fábrica e reenvia o filtro.
class SettlementRuleListState extends SettlementRuleState {
  const SettlementRuleListState({
    this.items = const [],
    this.loading = false,
    this.request = const ListRequest(),
    this.sortOptions = const [],
    this.total,
  });

  final List<SettlementRuleListItem> items;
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

/// Modo formulário (buildável). [editing] null = contrato novo.
class SettlementRuleFormState extends SettlementRuleState {
  const SettlementRuleFormState({this.editing, this.saving = false});
  final SettlementRuleFull? editing;
  final bool saving;

  @override
  List<Object?> get props => [editing, saving];
}

/// Efeito one-shot de sucesso (listener-only) — a página entrega à ponte
/// (showSuccessFeedback → SnackBar, R1).
class SettlementRuleActionSuccess extends SettlementRuleState {
  const SettlementRuleActionSuccess(this.messageKey);

  /// Chave i18n ('register.saved' / 'register.deleted') — a ponte traduz.
  final String messageKey;

  @override
  List<Object?> get props => [messageKey];
}

/// Efeito one-shot de falha (listener-only). Carrega o [Failure] INTEIRO:
/// a ponte deriva a natureza (validation × erro técnico — R7) e o fields[]
/// ancora no campo do formulário.
class SettlementRuleActionFailure extends SettlementRuleState {
  const SettlementRuleActionFailure(this.failure);
  final Failure failure;

  @override
  List<Object?> get props => [failure];
}

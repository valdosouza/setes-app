part of 'merchandise_bloc.dart';

sealed class MerchandiseState extends Equatable {
  const MerchandiseState();

  @override
  List<Object?> get props => [];
}

/// Modo lista (buildável) — produtos da institution, uma página por vez:
/// além dos itens, o estado carrega filtro aplicado + metadados — a página
/// monta a barra da fábrica e reenvia [filter] ao navegar.
class MerchandiseListState extends MerchandiseState {
  const MerchandiseListState({
    this.items = const [],
    this.loading = false,
    this.filter = '',
    this.page = 1,
    this.pageSize,
    this.total,
    this.criteria = SearchCriteriaValues.empty,
  });

  final List<MerchandiseListItem> items;

  /// Critérios APLICADOS da pesquisa avançada (chips + recarga).
  final SearchCriteriaValues criteria;
  final bool loading;

  /// Filtro APLICADO (o mesmo usado na recarga pós-salvar/excluir).
  final String filter;
  final int page;

  /// null até a primeira resposta da API (barra só aparece com metadados).
  final int? pageSize;
  final int? total;

  @override
  List<Object?> get props =>
      [items, loading, filter, page, pageSize, total, criteria];
}

/// Modo formulário (buildável). [editing] null = produto novo; [prices] é
/// a grade INICIAL da aba Preços (do GET /:id na edição; das tabelas de
/// preço vivas, sem valor, no novo); [links] são as contagens do painel de
/// vínculos (GET /:id/links — null no novo ou quando a contagem falhou).
class MerchandiseFormState extends MerchandiseState {
  const MerchandiseFormState({
    this.editing,
    this.prices = const [],
    this.links,
    this.saving = false,
  });

  final MerchandiseFull? editing;
  final List<MerchandisePrice> prices;
  final MerchandiseLinks? links;
  final bool saving;

  @override
  List<Object?> get props => [editing, prices, links, saving];
}

/// Efeito one-shot de sucesso (listener-only) — a página entrega à ponte
/// (showSuccessFeedback → SnackBar, R1).
class MerchandiseActionSuccess extends MerchandiseState {
  const MerchandiseActionSuccess(this.messageKey);

  /// Chave i18n ('register.saved' / 'register.deleted') — a ponte traduz.
  final String messageKey;

  @override
  List<Object?> get props => [messageKey];
}

/// Efeito one-shot de falha (listener-only). Carrega o [Failure] INTEIRO:
/// a ponte deriva a natureza (validation × erro técnico com supportRef —
/// R7) e o fields[] ancora no campo do formulário.
class MerchandiseActionFailure extends MerchandiseState {
  const MerchandiseActionFailure(this.failure);
  final Failure failure;

  @override
  List<Object?> get props => [failure];
}

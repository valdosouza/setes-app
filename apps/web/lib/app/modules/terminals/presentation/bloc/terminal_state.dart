part of 'terminal_bloc.dart';

sealed class TerminalState extends Equatable {
  const TerminalState();

  @override
  List<Object?> get props => [];
}

/// Modo pesquisa (buildável) — itens da página + metadados da paginação.
class TerminalListState extends TerminalState {
  const TerminalListState({
    this.items = const [],
    this.loading = false,
    this.filter = '',
    this.page = 1,
    this.pageSize,
    this.total,
    this.criteria = SearchCriteriaValues.empty,
  });

  final List<TerminalEntity> items;
  final SearchCriteriaValues criteria;
  final bool loading;
  final String filter;
  final int page;
  final int? pageSize;
  final int? total;

  @override
  List<Object?> get props =>
      [items, loading, filter, page, pageSize, total, criteria];
}

/// Modo formulário (buildável). [editing] null = inclusão.
class TerminalFormState extends TerminalState {
  const TerminalFormState({this.editing, this.saving = false});
  final TerminalEntity? editing;
  final bool saving;

  @override
  List<Object?> get props => [editing, saving];
}

/// Efeito one-shot de sucesso (listener-only) — a página entrega à ponte.
class TerminalActionSuccess extends TerminalState {
  const TerminalActionSuccess(this.messageKey);
  final String messageKey;

  @override
  List<Object?> get props => [messageKey];
}

/// Efeito one-shot de falha (listener-only) — o [Failure] inteiro: a ponte
/// deriva a natureza e o fields[] ancora no campo do formulário.
class TerminalActionFailure extends TerminalState {
  const TerminalActionFailure(this.failure);
  final Failure failure;

  @override
  List<Object?> get props => [failure];
}

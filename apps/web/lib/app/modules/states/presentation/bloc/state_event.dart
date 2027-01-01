part of 'state_bloc.dart';

sealed class StateEvent extends Equatable {
  const StateEvent();

  @override
  List<Object?> get props => [];
}

/// Carrega/filtra a lista (também usado na abertura da página).
/// Paginação D3: [page] navega (filtro novo SEMPRE volta à página 1 na
/// tela); [pageSize] null mantém o tamanho corrente (1º load = config
/// page_size resolvida pela API — D4).
class StateListRequested extends StateEvent {
  const StateListRequested(this.filter,
      {this.page = 1, this.pageSize, this.criteria});
  final String filter;
  final int page;
  final int? pageSize;

  /// Pesquisa avançada (D-BA6/D-BA8): null MANTÉM os critérios correntes
  /// (filtro rápido e paginação não os apagam); instância nova substitui.
  final SearchCriteriaValues? criteria;

  @override
  List<Object?> get props => [filter, page, pageSize, criteria];
}

/// O usuário escolheu a ordem da lista (PAG.E2; null = ordem padrão): volta à
/// página 1, mantém filtro e critérios, e fica gravada para ele.
class StateSortRequested extends StateEvent {
  const StateSortRequested(this.sort);
  final ListSort? sort;

  @override
  List<Object?> get props => [sort];
}

class StateNewPressed extends StateEvent {
  const StateNewPressed();
}

class StateEditPressed extends StateEvent {
  const StateEditPressed(this.state);
  final StateEntity state;

  @override
  List<Object?> get props => [state];
}

/// Volta do formulário para a pesquisa SEM salvar.
class StateBackToListPressed extends StateEvent {
  const StateBackToListPressed();
}

class StateSaveRequested extends StateEvent {
  const StateSaveRequested({required this.state, required this.creating});
  final StateEntity state;
  final bool creating;

  @override
  List<Object?> get props => [state, creating];
}

class StateDeleteRequested extends StateEvent {
  const StateDeleteRequested(this.id);
  final int id;

  @override
  List<Object?> get props => [id];
}

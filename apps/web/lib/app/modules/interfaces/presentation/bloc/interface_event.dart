part of 'interface_bloc.dart';

sealed class InterfaceEvent extends Equatable {
  const InterfaceEvent();

  @override
  List<Object?> get props => [];
}

/// Carrega/filtra a lista (também usado na abertura da página).
/// Paginação D3: [page] navega (filtro novo SEMPRE volta à página 1 na
/// tela); [pageSize] null mantém o tamanho corrente (1º load = config
/// page_size resolvida pela API — D4).
class InterfaceListRequested extends InterfaceEvent {
  const InterfaceListRequested(this.filter,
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
class InterfaceSortRequested extends InterfaceEvent {
  const InterfaceSortRequested(this.sort);
  final ListSort? sort;

  @override
  List<Object?> get props => [sort];
}

class InterfaceNewPressed extends InterfaceEvent {
  const InterfaceNewPressed();
}

class InterfaceEditPressed extends InterfaceEvent {
  const InterfaceEditPressed(this.entity);
  final InterfaceEntity entity;

  @override
  List<Object?> get props => [entity];
}

/// Volta do formulário para a pesquisa SEM salvar.
class InterfaceBackToListPressed extends InterfaceEvent {
  const InterfaceBackToListPressed();
}

class InterfaceSaveRequested extends InterfaceEvent {
  const InterfaceSaveRequested({required this.entity, required this.creating});
  final InterfaceEntity entity;
  final bool creating;

  @override
  List<Object?> get props => [entity, creating];
}

class InterfaceDeleteRequested extends InterfaceEvent {
  const InterfaceDeleteRequested(this.id);
  final int id;

  @override
  List<Object?> get props => [id];
}

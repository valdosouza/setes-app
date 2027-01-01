part of 'service_list_bloc.dart';

sealed class ServiceListEvent extends Equatable {
  const ServiceListEvent();

  @override
  List<Object?> get props => [];
}

/// Carrega/filtra a lista (também usado na abertura da página).
/// Paginação D3: [page] navega (filtro novo SEMPRE volta à página 1 na
/// tela); [pageSize] null mantém o tamanho corrente (1º load = config
/// page_size resolvida pela API — D4).
class ServiceListListRequested extends ServiceListEvent {
  const ServiceListListRequested(this.filter,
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
class ServiceListSortRequested extends ServiceListEvent {
  const ServiceListSortRequested(this.sort);
  final ListSort? sort;

  @override
  List<Object?> get props => [sort];
}

class ServiceListNewPressed extends ServiceListEvent {
  const ServiceListNewPressed();
}

class ServiceListEditPressed extends ServiceListEvent {
  const ServiceListEditPressed(this.item);
  final ServiceListEntity item;

  @override
  List<Object?> get props => [item];
}

/// Volta do formulário para a pesquisa SEM salvar.
class ServiceListBackToListPressed extends ServiceListEvent {
  const ServiceListBackToListPressed();
}

class ServiceListSaveRequested extends ServiceListEvent {
  const ServiceListSaveRequested({required this.item, required this.creating});
  final ServiceListEntity item;
  final bool creating;

  @override
  List<Object?> get props => [item, creating];
}

class ServiceListDeleteRequested extends ServiceListEvent {
  const ServiceListDeleteRequested(this.id);
  final String id;

  @override
  List<Object?> get props => [id];
}

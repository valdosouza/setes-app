part of 'cfop_bloc.dart';

sealed class CfopEvent extends Equatable {
  const CfopEvent();

  @override
  List<Object?> get props => [];
}

/// Carrega/filtra a lista (também usado na abertura da página).
/// Paginação D3: [page] navega (filtro novo SEMPRE volta à página 1 na
/// tela); [pageSize] null mantém o tamanho corrente (1º load = config
/// page_size resolvida pela API — D4).
class CfopListRequested extends CfopEvent {
  const CfopListRequested(this.filter,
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
class CfopSortRequested extends CfopEvent {
  const CfopSortRequested(this.sort);
  final ListSort? sort;

  @override
  List<Object?> get props => [sort];
}

class CfopNewPressed extends CfopEvent {
  const CfopNewPressed();
}

class CfopEditPressed extends CfopEvent {
  const CfopEditPressed(this.cfop);
  final CfopEntity cfop;

  @override
  List<Object?> get props => [cfop];
}

/// Volta do formulário para a pesquisa SEM salvar.
class CfopBackToListPressed extends CfopEvent {
  const CfopBackToListPressed();
}

class CfopSaveRequested extends CfopEvent {
  const CfopSaveRequested({required this.cfop, required this.creating});
  final CfopEntity cfop;
  final bool creating;

  @override
  List<Object?> get props => [cfop, creating];
}

class CfopDeleteRequested extends CfopEvent {
  const CfopDeleteRequested(this.id);
  final String id;

  @override
  List<Object?> get props => [id];
}

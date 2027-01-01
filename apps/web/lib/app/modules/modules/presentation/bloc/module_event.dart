part of 'module_bloc.dart';

sealed class ModuleEvent extends Equatable {
  const ModuleEvent();

  @override
  List<Object?> get props => [];
}

/// Carrega/filtra a lista (também usado na abertura da página).
/// Paginação D3: [page] navega (filtro novo SEMPRE volta à página 1 na
/// tela); [pageSize] null mantém o tamanho corrente (1º load = config
/// page_size resolvida pela API — D4).
class ModuleListRequested extends ModuleEvent {
  const ModuleListRequested(this.filter,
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
class ModuleSortRequested extends ModuleEvent {
  const ModuleSortRequested(this.sort);
  final ListSort? sort;

  @override
  List<Object?> get props => [sort];
}

class ModuleNewPressed extends ModuleEvent {
  const ModuleNewPressed();
}

class ModuleEditPressed extends ModuleEvent {
  const ModuleEditPressed(this.module);
  final ModuleEntity module;

  @override
  List<Object?> get props => [module];
}

/// Volta do formulário para a pesquisa SEM salvar.
class ModuleBackToListPressed extends ModuleEvent {
  const ModuleBackToListPressed();
}

class ModuleSaveRequested extends ModuleEvent {
  const ModuleSaveRequested({required this.module, required this.creating});
  final ModuleEntity module;
  final bool creating;

  @override
  List<Object?> get props => [module, creating];
}

class ModuleDeleteRequested extends ModuleEvent {
  const ModuleDeleteRequested(this.id);
  final int id;

  @override
  List<Object?> get props => [id];
}

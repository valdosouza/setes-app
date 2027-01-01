part of 'city_bloc.dart';

sealed class CityEvent extends Equatable {
  const CityEvent();

  @override
  List<Object?> get props => [];
}

/// Carrega/filtra a lista (também usado na abertura da página).
/// Paginação D3: [page] navega (filtro novo SEMPRE volta à página 1 na
/// tela); [pageSize] null mantém o tamanho corrente (1º load = config
/// page_size resolvida pela API — D4).
class CityListRequested extends CityEvent {
  const CityListRequested(this.filter,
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
class CitySortRequested extends CityEvent {
  const CitySortRequested(this.sort);
  final ListSort? sort;

  @override
  List<Object?> get props => [sort];
}

class CityNewPressed extends CityEvent {
  const CityNewPressed();
}

class CityEditPressed extends CityEvent {
  const CityEditPressed(this.city);
  final CityEntity city;

  @override
  List<Object?> get props => [city];
}

/// Volta do formulário para a pesquisa SEM salvar.
class CityBackToListPressed extends CityEvent {
  const CityBackToListPressed();
}

class CitySaveRequested extends CityEvent {
  const CitySaveRequested({required this.city, required this.creating});
  final CityEntity city;
  final bool creating;

  @override
  List<Object?> get props => [city, creating];
}

class CityDeleteRequested extends CityEvent {
  const CityDeleteRequested(this.id);
  final int id;

  @override
  List<Object?> get props => [id];
}

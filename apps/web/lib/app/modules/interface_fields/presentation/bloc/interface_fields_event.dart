part of 'interface_fields_bloc.dart';

sealed class InterfaceFieldsEvent extends Equatable {
  const InterfaceFieldsEvent();

  @override
  List<Object?> get props => [];
}

/// Carrega/filtra a vitrine (também usado na abertura da página).
/// Paginação D3: [page] navega (filtro novo SEMPRE volta à página 1 na
/// tela); [pageSize] null mantém o tamanho corrente (1º load = config
/// page_size resolvida pela API — D4).
class InterfaceFieldsVitrineRequested extends InterfaceFieldsEvent {
  const InterfaceFieldsVitrineRequested(this.filter,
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

/// O usuário escolheu a ordem da vitrine (PAG.E2; null = ordem padrão): volta
/// à página 1, mantém filtro e critérios, e fica gravada para ele.
class InterfaceFieldsSortRequested extends InterfaceFieldsEvent {
  const InterfaceFieldsSortRequested(this.sort);
  final ListSort? sort;

  @override
  List<Object?> get props => [sort];
}

/// Abre a lista de campos de uma interface ADQUIRIDA.
class InterfaceFieldsInterfaceOpened extends InterfaceFieldsEvent {
  const InterfaceFieldsInterfaceOpened(this.iface);
  final InterfaceVitrineEntity iface;

  @override
  List<Object?> get props => [iface];
}

/// Volta da lista de campos para a vitrine.
class InterfaceFieldsBackToVitrine extends InterfaceFieldsEvent {
  const InterfaceFieldsBackToVitrine();
}

/// Salva a config de UM campo (caption/required/mask — decisão 3).
class InterfaceFieldsFieldSaveRequested extends InterfaceFieldsEvent {
  const InterfaceFieldsFieldSaveRequested({
    required this.fieldName,
    this.caption,
    this.required = false,
    this.mask,
  });

  final String fieldName;
  final String? caption;
  final bool required;
  final String? mask;

  @override
  List<Object?> get props => [fieldName, caption, required, mask];
}

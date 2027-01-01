part of 'institution_interfaces_bloc.dart';

sealed class InstitutionInterfacesState extends Equatable {
  const InstitutionInterfacesState();

  @override
  List<Object?> get props => [];
}

/// Lista paginada de estabelecimentos (buildável).
class InstitutionInterfacesListState extends InstitutionInterfacesState {
  const InstitutionInterfacesListState({
    this.items = const [],
    this.loading = false,
    this.request = const ListRequest(),
    this.sortOptions = const [],
    this.total,
  });

  final List<ClientInstitutionEntity> items;
  final bool loading;

  /// O pedido corrente do bloc: filtro, página e ordem (o mesmo usado
  /// na volta do detalhe).
  final ListRequest request;

  /// Os campos de ordenação que a API ofereceu — vão em TODA emissão, para o
  /// "Ordenar por" não sumir (nem perder o foco) enquanto a lista recarrega.
  final List<ListSortOption> sortOptions;

  /// null até a resposta da API (barra só aparece com metadados).
  final int? total;

  @override
  List<Object?> get props => [items.map((e) => e.id).toList(), loading, request, sortOptions, total];
}

/// Interfaces do estabelecimento aberto (buildável).
class InstitutionInterfacesDetailState extends InstitutionInterfacesState {
  const InstitutionInterfacesDetailState(this.client);
  final ClientInstitutionEntity client;

  @override
  List<Object?> get props => [client.id];
}

/// Falha one-shot (listener-only) — a ponte deriva a natureza (R7).
class InstitutionInterfacesActionFailure extends InstitutionInterfacesState {
  const InstitutionInterfacesActionFailure(this.failure);
  final Failure failure;

  @override
  List<Object?> get props => [failure];
}

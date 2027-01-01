part of 'interface_configs_bloc.dart';

sealed class InterfaceConfigsState extends Equatable {
  const InterfaceConfigsState();

  @override
  List<Object?> get props => [];
}

/// Vitrine de interfaces (buildável) — mostra TODAS, marcando adquiridas.
/// Paginação D3: além dos itens da página, o estado carrega o pedido corrente
/// + metadados — a página monta a barra da fábrica e reenvia o filtro ao
/// navegar.
class InterfaceConfigsVitrineState extends InterfaceConfigsState {
  const InterfaceConfigsVitrineState({
    this.items = const [],
    this.loading = false,
    this.request = const ListRequest(),
    this.sortOptions = const [],
    this.total,
  });

  final List<InterfaceVitrineEntity> items;
  final bool loading;

  /// O pedido corrente do bloc: filtro, página, critérios e ordem (o mesmo
  /// usado na recarga ao voltar da lista de configs).
  final ListRequest request;

  /// Os campos de ordenação que a API ofereceu — vão em TODA emissão, para o
  /// "Ordenar por" não sumir (nem perder o foco) enquanto a lista recarrega.
  final List<ListSortOption> sortOptions;

  /// null até a resposta da API (barra só aparece com metadados).
  final int? total;

  @override
  List<Object?> get props => [items, loading, request, sortOptions, total];
}

/// Configurações da interface aberta (buildável).
class InterfaceConfigsConfigsState extends InterfaceConfigsState {
  const InterfaceConfigsConfigsState({
    required this.iface,
    this.configs = const [],
    this.loading = false,
    this.saving = false,
  });

  final InterfaceVitrineEntity iface;
  final List<InterfaceConfigEntity> configs;
  final bool loading;
  final bool saving;

  @override
  List<Object?> get props => [iface, configs, loading, saving];
}

/// Efeito one-shot de sucesso (listener-only) — a página entrega à ponte
/// (showSuccessFeedback → SnackBar, R1).
class InterfaceConfigsActionSuccess extends InterfaceConfigsState {
  const InterfaceConfigsActionSuccess(this.messageKey);
  final String messageKey;

  @override
  List<Object?> get props => [messageKey];
}

/// Efeito one-shot de falha (listener-only). Carrega o [Failure] INTEIRO:
/// a ponte deriva a natureza (validation × erro técnico com supportRef — R7).
class InterfaceConfigsActionFailure extends InterfaceConfigsState {
  const InterfaceConfigsActionFailure(this.failure);
  final Failure failure;

  @override
  List<Object?> get props => [failure];
}

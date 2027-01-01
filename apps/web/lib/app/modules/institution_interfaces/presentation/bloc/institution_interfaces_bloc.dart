import 'dart:async';

import 'package:core/core.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entity/client_institution_entity.dart';
import '../../domain/usecase/institution_interfaces_getlist.dart';

part 'institution_interfaces_event.dart';
part 'institution_interfaces_state.dart';

/// Orquestra a tela "Interfaces dos clientes" (D-PV11): lista paginada de
/// estabelecimentos ↔ as interfaces do estabelecimento aberto (a aba
/// compartilhada carrega e grava sozinha pela fonte do módulo).
class InstitutionInterfacesBloc extends Bloc<InstitutionInterfacesEvent, InstitutionInterfacesState> {
  InstitutionInterfacesBloc({required this.getList, required this.sortPreference})
      : super(const InstitutionInterfacesListState(loading: true)) {
    on<InstitutionInterfacesListRequested>(_onListRequested);
    on<InstitutionInterfacesSortRequested>(_onSortRequested);
    on<InstitutionInterfacesOpened>((event, emit) {
      _turn++;
      emit(InstitutionInterfacesDetailState(event.client));
    });
    on<InstitutionInterfacesBackToList>((event, emit) => _reload(emit));
  }

  final InstitutionInterfacesGetlist getList;
  final ListSortPreference sortPreference;

  /// O último pedido aplicado — a volta do detalhe devolve o usuário onde
  /// estava, na mesma ordem. O bloc é singleton do módulo — sair da tela =
  /// módulo descartado = limpa.
  ListRequest _request = const ListRequest();
  List<ListSortOption> _sortOptions = const [];

  /// A leitura da ordem gravada, uma por visita: toda carga espera por ela.
  Future<void>? _opening;

  /// Número da última carga: resposta de uma anterior é descartada (duas
  /// trocas rápidas de direção não podem terminar na antiga).
  int _turn = 0;

  Future<void> _openWithSavedSort() => _opening ??= sortPreference
      .sortOf(ListSortKeys.institutionInterfaces)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  InstitutionInterfacesListState _listState({
    List<ClientInstitutionEntity> items = const [],
    bool loading = false,
    int? total,
  }) =>
      InstitutionInterfacesListState(
        items: items,
        loading: loading,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  Future<void> _onListRequested(
      InstitutionInterfacesListRequested event, Emitter<InstitutionInterfacesState> emit) async {
    _request = ListRequest(
      filter: event.filter,
      page: event.page,
      pageSize: event.pageSize ?? _request.pageSize,
      sort: _request.sort,
    );
    await _reload(emit);
  }

  /// Gravar não segura a tela, e a falha é silenciosa (a ordem segue valendo
  /// nesta visita).
  Future<void> _onSortRequested(
      InstitutionInterfacesSortRequested event, Emitter<InstitutionInterfacesState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.institutionInterfaces, event.sort));
    await _reload(emit);
  }

  Future<void> _reload(Emitter<InstitutionInterfacesState> emit) async {
    final turn = ++_turn;
    // a tela já mostra o filtro pedido enquanto a ordem gravada chega
    emit(_listState(loading: true));
    await _openWithSavedSort();
    if (turn != _turn) return;
    final result = await getList(_request);
    if (turn != _turn) return;
    await result.fold(
      (failure) async {
        emit(InstitutionInterfacesActionFailure(failure));
        emit(_listState());
      },
      (paged) async {
        // Página esvaziou (filtro/clamp) → recua para a última existente.
        if (paged.items.isEmpty && paged.total > 0 && paged.page > 1) {
          _request = _request.withPage(paged.pageCount);
          return _reload(emit);
        }
        // A resposta é a fonte da verdade (clamp/config da API — D4/D5).
        _request = _request.withApplied(paged);
        _sortOptions = paged.sortOptions;
        emit(_listState(items: paged.items, total: paged.total));
      },
    );
  }
}

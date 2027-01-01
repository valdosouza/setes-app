import 'dart:async';

import 'package:core/core.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entity/service_list_entity.dart';
import '../../domain/usecase/service_list_delete.dart';
import '../../domain/usecase/service_list_getlist.dart';
import '../../domain/usecase/service_list_post.dart';
import '../../domain/usecase/service_list_put.dart';

import '../../../../shared/search/search_criterion.dart';

part 'service_list_event.dart';
part 'service_list_state.dart';

/// Orquestra o CRUD da Lista de Serviços: alterna pesquisa ↔ formulário e
/// executa as operações via usecases (ARQUITETURA_MODULOS.md — a fábrica
/// Register* é apresentação pura; sucesso/erro viram estados one-shot que a
/// página entrega à PONTE de feedback — Framework de Mensagens, Onda B).
class ServiceListBloc extends Bloc<ServiceListEvent, ServiceListState> {
  ServiceListBloc({
    required this.getlist,
    required this.post,
    required this.put,
    required this.delete,
    required this.sortPreference,
  }) : super(const ServiceListListState(loading: true)) {
    on<ServiceListListRequested>(_onListRequested);
    on<ServiceListSortRequested>(_onSortRequested);
    on<ServiceListNewPressed>((event, emit) {
      _turn++;
      emit(const ServiceListFormState());
    });
    on<ServiceListEditPressed>((event, emit) {
      _turn++;
      emit(ServiceListFormState(editing: event.item));
    });
    on<ServiceListBackToListPressed>((event, emit) => _reload(emit));
    on<ServiceListSaveRequested>(_onSaveRequested);
    on<ServiceListDeleteRequested>(_onDeleteRequested);
  }

  final ServiceListGetlist getlist;
  final ServiceListPost post;
  final ServiceListPut put;
  final ServiceListDelete delete;
  final ListSortPreference sortPreference;

  /// O último pedido aplicado — recarga após salvar/excluir/voltar devolve o
  /// usuário exatamente onde estava (paginação, critério 6), com os critérios
  /// (D-BA8) e a ordem. O bloc é singleton do módulo — sair da tela = módulo
  /// descartado = limpa.
  ListRequest _request = const ListRequest();
  List<ListSortOption> _sortOptions = const [];

  /// A leitura da ordem gravada, uma por visita: toda carga espera por ela.
  Future<void>? _opening;

  /// Número da última carga: resposta de uma anterior é descartada (duas
  /// trocas rápidas de direção não podem terminar na antiga).
  int _turn = 0;

  Future<void> _openWithSavedSort() => _opening ??= sortPreference
      .sortOf(ListSortKeys.serviceList)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  ServiceListListState _listState({
    List<ServiceListEntity> items = const [],
    bool loading = false,
    int? total,
  }) =>
      ServiceListListState(
        items: items,
        loading: loading,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  Future<void> _onListRequested(
      ServiceListListRequested event, Emitter<ServiceListState> emit) async {
    _request = ListRequest(
      filter: event.filter,
      page: event.page,
      pageSize: event.pageSize ?? _request.pageSize,
      criteria: event.criteria ?? _request.criteria,
      sort: _request.sort,
    );
    await _reload(emit);
  }

  /// Gravar não segura a tela, e a falha é silenciosa (a ordem segue valendo
  /// nesta visita).
  Future<void> _onSortRequested(
      ServiceListSortRequested event, Emitter<ServiceListState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.serviceList, event.sort));
    await _reload(emit);
  }

  Future<void> _reload(Emitter<ServiceListState> emit) async {
    final turn = ++_turn;
    // a tela já mostra o filtro pedido enquanto a ordem gravada chega
    emit(_listState(loading: true));
    await _openWithSavedSort();
    if (turn != _turn) return;
    final result = await getlist(_request);
    if (turn != _turn) return;
    await result.fold(
      (failure) async {
        // Q-BA16 (a): critério recusado pela API é DESCARTADO, o usuário é
        // avisado e a lista recarrega com os demais — nunca fica travada.
        final pruned = _request.criteria.withoutRejected(failure);
        if (pruned != null) {
          _request = _request.withCriteria(pruned).withPage(_request.page);
          emit(ServiceListActionFailure(searchCriterionRemoved(failure)));
          return _reload(emit);
        }
        emit(ServiceListActionFailure(failure));
        emit(_listState());
      },
      (paged) async {
        // Página esvaziou (ex.: exclusão do último item) → recua para a
        // última página existente em vez de mostrar lista vazia.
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

  Future<void> _onSaveRequested(
      ServiceListSaveRequested event, Emitter<ServiceListState> emit) async {
    emit(ServiceListFormState(
        editing: event.creating ? null : event.item, saving: true));
    final result =
        event.creating ? await post(event.item) : await put(event.item);
    await result.fold(
      (failure) async {
        emit(ServiceListActionFailure(failure));
        emit(ServiceListFormState(editing: event.creating ? null : event.item));
      },
      (_) async {
        emit(const ServiceListActionSuccess('register.saved'));
        await _reload(emit);
      },
    );
  }

  Future<void> _onDeleteRequested(
      ServiceListDeleteRequested event, Emitter<ServiceListState> emit) async {
    final result = await delete(event.id);
    await result.fold(
      (failure) async => emit(ServiceListActionFailure(failure)),
      (_) async {
        emit(const ServiceListActionSuccess('register.deleted'));
        await _reload(emit);
      },
    );
  }
}

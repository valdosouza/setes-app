import 'dart:async';

import 'package:core/core.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entity/cfop_entity.dart';
import '../../domain/usecase/cfop_delete.dart';
import '../../domain/usecase/cfop_getlist.dart';
import '../../domain/usecase/cfop_post.dart';
import '../../domain/usecase/cfop_put.dart';

import '../../../../shared/search/search_criterion.dart';

part 'cfop_event.dart';
part 'cfop_state.dart';

/// Orquestra o CRUD de CFOP: alterna pesquisa ↔ formulário e executa as
/// operações via usecases (ARQUITETURA_MODULOS.md — a fábrica Register* é
/// apresentação pura; sucesso/erro viram estados one-shot que a página
/// entrega à PONTE de feedback — Framework de Mensagens, Onda B).
class CfopBloc extends Bloc<CfopEvent, CfopState> {
  CfopBloc({
    required this.getlist,
    required this.post,
    required this.put,
    required this.delete,
    required this.sortPreference,
  }) : super(const CfopListState(loading: true)) {
    on<CfopListRequested>(_onListRequested);
    on<CfopSortRequested>(_onSortRequested);
    on<CfopNewPressed>((event, emit) {
      _turn++;
      emit(const CfopFormState());
    });
    on<CfopEditPressed>((event, emit) {
      _turn++;
      emit(CfopFormState(editing: event.cfop));
    });
    on<CfopBackToListPressed>((event, emit) => _reload(emit));
    on<CfopSaveRequested>(_onSaveRequested);
    on<CfopDeleteRequested>(_onDeleteRequested);
  }

  final CfopGetlist getlist;
  final CfopPost post;
  final CfopPut put;
  final CfopDelete delete;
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
      .sortOf(ListSortKeys.cfop)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  CfopListState _listState({
    List<CfopEntity> items = const [],
    bool loading = false,
    int? total,
  }) =>
      CfopListState(
        items: items,
        loading: loading,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  Future<void> _onListRequested(
      CfopListRequested event, Emitter<CfopState> emit) async {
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
      CfopSortRequested event, Emitter<CfopState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.cfop, event.sort));
    await _reload(emit);
  }

  Future<void> _reload(Emitter<CfopState> emit) async {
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
          emit(CfopActionFailure(searchCriterionRemoved(failure)));
          return _reload(emit);
        }
        emit(CfopActionFailure(failure));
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
      CfopSaveRequested event, Emitter<CfopState> emit) async {
    emit(CfopFormState(
        editing: event.creating ? null : event.cfop, saving: true));
    final result =
        event.creating ? await post(event.cfop) : await put(event.cfop);
    await result.fold(
      (failure) async {
        emit(CfopActionFailure(failure));
        emit(CfopFormState(editing: event.creating ? null : event.cfop));
      },
      (_) async {
        emit(const CfopActionSuccess('register.saved'));
        await _reload(emit);
      },
    );
  }

  Future<void> _onDeleteRequested(
      CfopDeleteRequested event, Emitter<CfopState> emit) async {
    final result = await delete(event.id);
    await result.fold(
      (failure) async => emit(CfopActionFailure(failure)),
      (_) async {
        emit(const CfopActionSuccess('register.deleted'));
        await _reload(emit);
      },
    );
  }
}

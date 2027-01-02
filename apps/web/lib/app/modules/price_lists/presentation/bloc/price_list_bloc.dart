import 'dart:async';

import 'package:core/core.dart';
import 'package:dartz/dartz.dart' show unit;
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entity/price_list_entity.dart';
import '../../domain/usecase/price_list_delete.dart';
import '../../domain/usecase/price_list_get.dart';
import '../../domain/usecase/price_list_getlist.dart';
import '../../domain/usecase/price_list_post.dart';
import '../../domain/usecase/price_list_put.dart';

import '../../../../shared/search/search_criterion.dart';

part 'price_list_event.dart';
part 'price_list_state.dart';

/// Orquestra as Tabelas de Preço (D7 do prompt_modulo_services.md):
/// lista ↔ formulário. Filtro REMOTO (?filter=) e paginação no molde
/// bank_accounts.
class PriceListBloc extends Bloc<PriceListEvent, PriceListState> {
  PriceListBloc({
    required this.getlist,
    required this.get,
    required this.post,
    required this.put,
    required this.delete,
    required this.sortPreference,
  }) : super(const PriceListListState(loading: true)) {
    on<PriceListListRequested>(_onListRequested);
    on<PriceListSortRequested>(_onSortRequested);
    on<PriceListNewPressed>((event, emit) {
      _turn++;
      _editing = null;
      emit(const PriceListFormState());
    });
    on<PriceListEditPressed>(_onEditPressed);
    on<PriceListBackToListPressed>((event, emit) => _reload(emit));
    on<PriceListSaveRequested>(_onSaveRequested);
    on<PriceListDeleteRequested>(_onDeleteRequested);
  }

  final PriceListGetlist getlist;
  final PriceListGet get;
  final PriceListPost post;
  final PriceListPut put;
  final PriceListDelete delete;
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
      .sortOf(ListSortKeys.priceLists)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  PriceListListState _listState({
    List<PriceListEntity> items = const [],
    bool loading = false,
    int? total,
  }) =>
      PriceListListState(
        items: items,
        loading: loading,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  /// Tabela aberta no form (null = nova) — preserva o editing nos
  /// re-emits de saving/falha.
  PriceListEntity? _editing;

  Future<void> _onListRequested(
      PriceListListRequested event, Emitter<PriceListState> emit) async {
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
      PriceListSortRequested event, Emitter<PriceListState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.priceLists, event.sort));
    await _reload(emit);
  }

  Future<void> _reload(Emitter<PriceListState> emit) async {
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
          emit(PriceListActionFailure(searchCriterionRemoved(failure)));
          return _reload(emit);
        }
        emit(PriceListActionFailure(failure));
        emit(_listState());
      },
      (paged) async {
        // Página esvaziou (ex.: exclusão do último item) → recua para a
        // última página existente em vez de mostrar lista vazia.
        if (paged.items.isEmpty && paged.total > 0 && paged.page > 1) {
          _request = _request.withPage(paged.pageCount);
          return _reload(emit);
        }
        // A resposta é a fonte da verdade (clamp/config da API).
        _request = _request.withApplied(paged);
        _sortOptions = paged.sortOptions;
        emit(_listState(items: paged.items, total: paged.total));
      },
    );
  }

  Future<void> _onEditPressed(
      PriceListEditPressed event, Emitter<PriceListState> emit) async {
    final shown = state;
    final turn = ++_turn;
    emit(shown is PriceListListState
        ? _listState(items: shown.items, total: shown.total, loading: true)
        : _listState(loading: true));
    final result = await get(event.id);
    await result.fold(
      (failure) async {
        final current = state;
        emit(PriceListActionFailure(failure));
        if (turn != _turn) {
          // algo mais novo aconteceu durante a leitura: só o aviso
          emit(current);
        } else if (shown is PriceListListState && !shown.loading) {
          emit(shown);
        } else {
          await _reload(emit);
        }
      },
      (entity) async {
        _editing = entity;
        emit(PriceListFormState(editing: entity));
      },
    );
  }

  Future<void> _onSaveRequested(
      PriceListSaveRequested event, Emitter<PriceListState> emit) async {
    emit(PriceListFormState(editing: _editing, saving: true));

    final result = event.editingId != null
        ? await put(event.editingId!, event.input)
        : (await post(event.input)).map((_) => unit);

    await result.fold(
      (failure) async {
        emit(PriceListActionFailure(failure));
        // Mesmo editing → o form continua montado: preserva o que o
        // usuário digitou e permite ancorar o fields[] no campo.
        emit(PriceListFormState(editing: _editing));
      },
      (_) async {
        emit(const PriceListActionSuccess('register.saved'));
        await _reload(emit);
      },
    );
  }

  Future<void> _onDeleteRequested(
      PriceListDeleteRequested event, Emitter<PriceListState> emit) async {
    final result = await delete(event.id);
    await result.fold(
      (failure) async => emit(PriceListActionFailure(failure)),
      (_) async {
        emit(const PriceListActionSuccess('register.deleted'));
        await _reload(emit);
      },
    );
  }
}

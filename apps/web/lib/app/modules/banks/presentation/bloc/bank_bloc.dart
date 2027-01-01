import 'dart:async';

import 'package:core/core.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entity/bank_entity.dart';
import '../../domain/usecase/bank_delete.dart';
import '../../domain/usecase/bank_getlist.dart';
import '../../domain/usecase/bank_post.dart';
import '../../domain/usecase/bank_put.dart';

import '../../../../shared/search/search_criterion.dart';

part 'bank_event.dart';
part 'bank_state.dart';

/// Orquestra o CRUD de Banco: alterna pesquisa ↔ formulário e executa
/// as operações via usecases (ARQUITETURA_MODULOS.md — a fábrica Register*
/// é apresentação pura; sucesso/erro viram estados one-shot que a página
/// entrega à PONTE de feedback — Framework de Mensagens, Onda B).
class BankBloc extends Bloc<BankEvent, BankState> {
  BankBloc({
    required this.getlist,
    required this.post,
    required this.put,
    required this.delete,
    required this.sortPreference,
  }) : super(const BankListState(loading: true)) {
    on<BankListRequested>(_onListRequested);
    on<BankSortRequested>(_onSortRequested);
    on<BankNewPressed>((event, emit) {
      _turn++;
      emit(const BankFormState());
    });
    on<BankEditPressed>((event, emit) {
      _turn++;
      emit(BankFormState(editing: event.bank));
    });
    on<BankBackToListPressed>((event, emit) => _reload(emit));
    on<BankSaveRequested>(_onSaveRequested);
    on<BankDeleteRequested>(_onDeleteRequested);
  }

  final BankGetlist getlist;
  final BankPost post;
  final BankPut put;
  final BankDelete delete;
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
      .sortOf(ListSortKeys.banks)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  BankListState _listState({
    List<BankEntity> items = const [],
    bool loading = false,
    int? total,
  }) =>
      BankListState(
        items: items,
        loading: loading,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  Future<void> _onListRequested(
      BankListRequested event, Emitter<BankState> emit) async {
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
      BankSortRequested event, Emitter<BankState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.banks, event.sort));
    await _reload(emit);
  }

  Future<void> _reload(Emitter<BankState> emit) async {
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
          emit(BankActionFailure(searchCriterionRemoved(failure)));
          return _reload(emit);
        }
        emit(BankActionFailure(failure));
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
      BankSaveRequested event, Emitter<BankState> emit) async {
    emit(BankFormState(
        editing: event.creating ? null : event.bank, saving: true));
    final result = event.creating
        ? await post(event.bank)
        : await put(event.bank);
    await result.fold(
      (failure) async {
        emit(BankActionFailure(failure));
        emit(BankFormState(
            editing: event.creating ? null : event.bank));
      },
      (_) async {
        emit(const BankActionSuccess('register.saved'));
        await _reload(emit);
      },
    );
  }

  Future<void> _onDeleteRequested(
      BankDeleteRequested event, Emitter<BankState> emit) async {
    final result = await delete(event.id);
    await result.fold(
      (failure) async => emit(BankActionFailure(failure)),
      (_) async {
        emit(const BankActionSuccess('register.deleted'));
        await _reload(emit);
      },
    );
  }
}

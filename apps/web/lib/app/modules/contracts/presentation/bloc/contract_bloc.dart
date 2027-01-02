import 'dart:async';

import 'package:core/core.dart';
import 'package:dartz/dartz.dart' show unit;
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entity/contract_entity.dart';
import '../../domain/usecase/contract_delete.dart';
import '../../domain/usecase/contract_get.dart';
import '../../domain/usecase/contract_getlist.dart';
import '../../domain/usecase/contract_post.dart';
import '../../domain/usecase/contract_put.dart';

import '../../../../shared/search/search_criterion.dart';

part 'contract_event.dart';
part 'contract_state.dart';

/// Orquestra os Contratos de serviço (Módulo Software House): lista ↔
/// formulário. A edição carrega o contrato COMPLETO (GET /:id) porque a
/// lista não traz itens; salvar envia os itens completos (a API
/// sincroniza por productId — DP3: mensalidade derivada, nunca enviada).
class ContractBloc extends Bloc<ContractEvent, ContractState> {
  ContractBloc({
    required this.getlist,
    required this.get,
    required this.post,
    required this.put,
    required this.delete,
    required this.sortPreference,
  }) : super(const ContractListState(loading: true)) {
    on<ContractListRequested>(_onListRequested);
    on<ContractSortRequested>(_onSortRequested);
    on<ContractNewPressed>((event, emit) {
      _turn++;
      _editing = null;
      emit(const ContractFormState());
    });
    on<ContractEditPressed>(_onEditPressed);
    on<ContractBackToListPressed>((event, emit) => _reload(emit));
    on<ContractSaveRequested>(_onSaveRequested);
    on<ContractDeleteRequested>(_onDeleteRequested);
  }

  final ContractGetlist getlist;
  final ContractGet get;
  final ContractPost post;
  final ContractPut put;
  final ContractDelete delete;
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
      .sortOf(ListSortKeys.contracts)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  ContractListState _listState({
    List<ContractListItem> items = const [],
    bool loading = false,
    int? total,
  }) =>
      ContractListState(
        items: items,
        loading: loading,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  /// Contrato aberto no form (null = novo) — preserva o editing nos
  /// re-emits de saving/falha.
  ContractFull? _editing;

  Future<void> _onListRequested(
      ContractListRequested event, Emitter<ContractState> emit) async {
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
      ContractSortRequested event, Emitter<ContractState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.contracts, event.sort));
    await _reload(emit);
  }

  Future<void> _reload(Emitter<ContractState> emit) async {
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
          emit(ContractActionFailure(searchCriterionRemoved(failure)));
          return _reload(emit);
        }
        emit(ContractActionFailure(failure));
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

  Future<void> _onEditPressed(
      ContractEditPressed event, Emitter<ContractState> emit) async {
    final shown = state;
    final turn = ++_turn;
    emit(shown is ContractListState
        ? _listState(items: shown.items, total: shown.total, loading: true)
        : _listState(loading: true));
    final result = await get(event.id);
    await result.fold(
      (failure) async {
        final current = state;
        emit(ContractActionFailure(failure));
        if (turn != _turn) {
          // algo mais novo aconteceu durante a leitura: só o aviso
          emit(current);
        } else if (shown is ContractListState && !shown.loading) {
          emit(shown);
        } else {
          await _reload(emit);
        }
      },
      (full) async {
        _editing = full;
        emit(ContractFormState(editing: full));
      },
    );
  }

  Future<void> _onSaveRequested(
      ContractSaveRequested event, Emitter<ContractState> emit) async {
    emit(ContractFormState(editing: _editing, saving: true));

    final result = event.editingId != null
        ? await put(event.editingId!, event.input)
        : (await post(event.input)).map((_) => unit);

    await result.fold(
      (failure) async {
        emit(ContractActionFailure(failure));
        // Mesmo editing → o form continua montado: preserva o que o
        // usuário digitou e permite ancorar o fields[] no campo.
        emit(ContractFormState(editing: _editing));
      },
      (_) async {
        emit(const ContractActionSuccess('register.saved'));
        await _reload(emit);
      },
    );
  }

  Future<void> _onDeleteRequested(
      ContractDeleteRequested event, Emitter<ContractState> emit) async {
    final result = await delete(event.id);
    await result.fold(
      (failure) async => emit(ContractActionFailure(failure)),
      (_) async {
        emit(const ContractActionSuccess('register.deleted'));
        await _reload(emit);
      },
    );
  }
}

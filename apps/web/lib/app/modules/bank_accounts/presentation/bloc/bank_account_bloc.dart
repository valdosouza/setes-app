import 'dart:async';

import 'package:core/core.dart';
import 'package:dartz/dartz.dart' show unit;
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entity/bank_account_entity.dart';
import '../../domain/usecase/bank_account_delete.dart';
import '../../domain/usecase/bank_account_get.dart';
import '../../domain/usecase/bank_account_getlist.dart';
import '../../domain/usecase/bank_account_post.dart';
import '../../domain/usecase/bank_account_put.dart';

import '../../../../shared/search/search_criterion.dart';

part 'bank_account_event.dart';
part 'bank_account_state.dart';

/// Orquestra as Contas Bancárias (Módulo Software House): lista ↔
/// formulário. A edição carrega a conta COMPLETA (GET /:id) porque a
/// lista não traz datas nem telefone; o filtro da tela é REMOTO
/// (?filter= — paginação D7, molde customers).
class BankAccountBloc extends Bloc<BankAccountEvent, BankAccountState> {
  BankAccountBloc({
    required this.getlist,
    required this.get,
    required this.post,
    required this.put,
    required this.delete,
    required this.sortPreference,
  }) : super(const BankAccountListState(loading: true)) {
    on<BankAccountListRequested>(_onListRequested);
    on<BankAccountSortRequested>(_onSortRequested);
    on<BankAccountNewPressed>((event, emit) {
      _turn++;
      _editing = null;
      emit(const BankAccountFormState());
    });
    on<BankAccountEditPressed>(_onEditPressed);
    on<BankAccountBackToListPressed>((event, emit) => _reload(emit));
    on<BankAccountSaveRequested>(_onSaveRequested);
    on<BankAccountDeleteRequested>(_onDeleteRequested);
  }

  final BankAccountGetlist getlist;
  final BankAccountGet get;
  final BankAccountPost post;
  final BankAccountPut put;
  final BankAccountDelete delete;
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
      .sortOf(ListSortKeys.bankAccounts)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  BankAccountListState _listState({
    List<BankAccountListItem> items = const [],
    bool loading = false,
    int? total,
  }) =>
      BankAccountListState(
        items: items,
        loading: loading,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  /// Conta aberta no form (null = nova) — preserva o editing nos
  /// re-emits de saving/falha.
  BankAccountFull? _editing;

  Future<void> _onListRequested(
      BankAccountListRequested event, Emitter<BankAccountState> emit) async {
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
      BankAccountSortRequested event, Emitter<BankAccountState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.bankAccounts, event.sort));
    await _reload(emit);
  }

  Future<void> _reload(Emitter<BankAccountState> emit) async {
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
          emit(BankAccountActionFailure(searchCriterionRemoved(failure)));
          return _reload(emit);
        }
        emit(BankAccountActionFailure(failure));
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
      BankAccountEditPressed event, Emitter<BankAccountState> emit) async {
    final shown = state;
    final turn = ++_turn;
    emit(shown is BankAccountListState
        ? _listState(items: shown.items, total: shown.total, loading: true)
        : _listState(loading: true));
    final result = await get(event.id);
    await result.fold(
      (failure) async {
        final current = state;
        emit(BankAccountActionFailure(failure));
        if (turn != _turn) {
          // algo mais novo aconteceu durante a leitura: só o aviso
          emit(current);
        } else if (shown is BankAccountListState && !shown.loading) {
          emit(shown);
        } else {
          await _reload(emit);
        }
      },
      (full) async {
        _editing = full;
        emit(BankAccountFormState(editing: full));
      },
    );
  }

  Future<void> _onSaveRequested(
      BankAccountSaveRequested event, Emitter<BankAccountState> emit) async {
    emit(BankAccountFormState(editing: _editing, saving: true));

    final result = event.editingId != null
        ? await put(event.editingId!, event.input)
        : (await post(event.input)).map((_) => unit);

    await result.fold(
      (failure) async {
        emit(BankAccountActionFailure(failure));
        // Mesmo editing → o form continua montado: preserva o que o
        // usuário digitou e permite ancorar o fields[] no campo.
        emit(BankAccountFormState(editing: _editing));
      },
      (_) async {
        emit(const BankAccountActionSuccess('register.saved'));
        await _reload(emit);
      },
    );
  }

  Future<void> _onDeleteRequested(
      BankAccountDeleteRequested event, Emitter<BankAccountState> emit) async {
    final result = await delete(event.id);
    await result.fold(
      (failure) async => emit(BankAccountActionFailure(failure)),
      (_) async {
        emit(const BankAccountActionSuccess('register.deleted'));
        await _reload(emit);
      },
    );
  }
}

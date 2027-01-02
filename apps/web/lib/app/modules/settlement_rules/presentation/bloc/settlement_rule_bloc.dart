import 'dart:async';

import 'package:core/core.dart';
import 'package:dartz/dartz.dart' show unit;
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entity/settlement_rule_entity.dart';
import '../../domain/usecase/settlement_rule_delete.dart';
import '../../domain/usecase/settlement_rule_get.dart';
import '../../domain/usecase/settlement_rule_getlist.dart';
import '../../domain/usecase/settlement_rule_post.dart';
import '../../domain/usecase/settlement_rule_put.dart';

import '../../../../shared/search/search_criterion.dart';

part 'settlement_rule_event.dart';
part 'settlement_rule_state.dart';

/// Orquestra os Regras de Recebimento (baixa automática por forma): lista ↔
/// formulário. A edição carrega o contrato COMPLETO (GET /:id — a lista
/// não traz a observação); o filtro da tela é REMOTO (?filter=), a lista
/// é paginada (molde bank_accounts).
class SettlementRuleBloc
    extends Bloc<SettlementRuleEvent, SettlementRuleState> {
  SettlementRuleBloc({
    required this.getlist,
    required this.get,
    required this.post,
    required this.put,
    required this.delete,
    required this.sortPreference,
  }) : super(const SettlementRuleListState(loading: true)) {
    on<SettlementRuleListRequested>(_onListRequested);
    on<SettlementRuleSortRequested>(_onSortRequested);
    on<SettlementRuleNewPressed>((event, emit) {
      _turn++;
      _editing = null;
      emit(const SettlementRuleFormState());
    });
    on<SettlementRuleEditPressed>(_onEditPressed);
    on<SettlementRuleBackToListPressed>((event, emit) => _reload(emit));
    on<SettlementRuleSaveRequested>(_onSaveRequested);
    on<SettlementRuleDeleteRequested>(_onDeleteRequested);
  }

  final SettlementRuleGetlist getlist;
  final SettlementRuleGet get;
  final SettlementRulePost post;
  final SettlementRulePut put;
  final SettlementRuleDelete delete;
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
      .sortOf(ListSortKeys.settlementRules)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  SettlementRuleListState _listState({
    List<SettlementRuleListItem> items = const [],
    bool loading = false,
    int? total,
  }) =>
      SettlementRuleListState(
        items: items,
        loading: loading,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  /// Contrato aberto no form (null = novo) — preserva o editing nos
  /// re-emits de saving/falha.
  SettlementRuleFull? _editing;

  Future<void> _onListRequested(SettlementRuleListRequested event,
      Emitter<SettlementRuleState> emit) async {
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
      SettlementRuleSortRequested event, Emitter<SettlementRuleState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.settlementRules, event.sort));
    await _reload(emit);
  }

  Future<void> _reload(Emitter<SettlementRuleState> emit) async {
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
          emit(SettlementRuleActionFailure(searchCriterionRemoved(failure)));
          return _reload(emit);
        }
        emit(SettlementRuleActionFailure(failure));
        emit(_listState());
      },
      (paged) async {
        // Página esvaziou (ex.: exclusão do último item) → recua para a
        // última página existente em vez de mostrar lista vazia.
        if (paged.items.isEmpty && paged.total > 0 && paged.page > 1) {
          _request = _request.withPage(paged.pageCount);
          return _reload(emit);
        }
        _request = _request.withApplied(paged);
        _sortOptions = paged.sortOptions;
        emit(_listState(items: paged.items, total: paged.total));
      },
    );
  }

  Future<void> _onEditPressed(SettlementRuleEditPressed event,
      Emitter<SettlementRuleState> emit) async {
    final shown = state;
    final turn = ++_turn;
    emit(shown is SettlementRuleListState
        ? _listState(items: shown.items, total: shown.total, loading: true)
        : _listState(loading: true));
    final result = await get(event.id);
    await result.fold(
      (failure) async {
        final current = state;
        emit(SettlementRuleActionFailure(failure));
        if (turn != _turn) {
          // algo mais novo aconteceu durante a leitura: só o aviso
          emit(current);
        } else if (shown is SettlementRuleListState && !shown.loading) {
          emit(shown);
        } else {
          await _reload(emit);
        }
      },
      (full) async {
        _editing = full;
        emit(SettlementRuleFormState(editing: full));
      },
    );
  }

  Future<void> _onSaveRequested(SettlementRuleSaveRequested event,
      Emitter<SettlementRuleState> emit) async {
    emit(SettlementRuleFormState(editing: _editing, saving: true));

    final result = event.editingId != null
        ? await put(event.editingId!, event.input)
        : (await post(event.input)).map((_) => unit);

    await result.fold(
      (failure) async {
        emit(SettlementRuleActionFailure(failure));
        // Mesmo editing → o form continua montado: preserva o que o
        // usuário digitou e permite ancorar o fields[] no campo.
        emit(SettlementRuleFormState(editing: _editing));
      },
      (_) async {
        emit(const SettlementRuleActionSuccess('register.saved'));
        await _reload(emit);
      },
    );
  }

  Future<void> _onDeleteRequested(SettlementRuleDeleteRequested event,
      Emitter<SettlementRuleState> emit) async {
    final result = await delete(event.id);
    await result.fold(
      (failure) async => emit(SettlementRuleActionFailure(failure)),
      (_) async {
        emit(const SettlementRuleActionSuccess('register.deleted'));
        await _reload(emit);
      },
    );
  }
}

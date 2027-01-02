import 'dart:async';

import 'package:core/core.dart';
import 'package:dartz/dartz.dart' show unit;
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entity/bank_charge_agreement_entity.dart';
import '../../domain/usecase/bank_charge_agreement_delete.dart';
import '../../domain/usecase/bank_charge_agreement_get.dart';
import '../../domain/usecase/bank_charge_agreement_getlist.dart';
import '../../domain/usecase/bank_charge_agreement_post.dart';
import '../../domain/usecase/bank_charge_agreement_put.dart';

import '../../../../shared/search/search_criterion.dart';

part 'bank_charge_agreement_event.dart';
part 'bank_charge_agreement_state.dart';

/// Orquestra as Carteiras de Cobrança: lista ↔ formulário. A edição carrega
/// a carteira COMPLETA (GET /:id) porque a lista não traz encargos/
/// instrução/protesto; o filtro da tela é REMOTO (?filter= — molde
/// bank_accounts/settlement_rules).
class BankChargeAgreementBloc
    extends Bloc<BankChargeAgreementEvent, BankChargeAgreementState> {
  BankChargeAgreementBloc({
    required this.getlist,
    required this.get,
    required this.post,
    required this.put,
    required this.delete,
    required this.sortPreference,
  }) : super(const BankChargeAgreementListState(loading: true)) {
    on<BankChargeAgreementListRequested>(_onListRequested);
    on<BankChargeAgreementSortRequested>(_onSortRequested);
    on<BankChargeAgreementNewPressed>((event, emit) {
      _turn++;
      _editing = null;
      emit(const BankChargeAgreementFormState());
    });
    on<BankChargeAgreementEditPressed>(_onEditPressed);
    on<BankChargeAgreementBackToListPressed>((event, emit) => _reload(emit));
    on<BankChargeAgreementSaveRequested>(_onSaveRequested);
    on<BankChargeAgreementDeleteRequested>(_onDeleteRequested);
  }

  final BankChargeAgreementGetlist getlist;
  final BankChargeAgreementGet get;
  final BankChargeAgreementPost post;
  final BankChargeAgreementPut put;
  final BankChargeAgreementDelete delete;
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
      .sortOf(ListSortKeys.bankChargeAgreements)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  BankChargeAgreementListState _listState({
    List<BankChargeAgreementListItem> items = const [],
    bool loading = false,
    int? total,
  }) =>
      BankChargeAgreementListState(
        items: items,
        loading: loading,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  /// Carteira aberta no form (null = nova) — preserva o editing nos
  /// re-emits de saving/falha.
  BankChargeAgreementFull? _editing;

  Future<void> _onListRequested(BankChargeAgreementListRequested event,
      Emitter<BankChargeAgreementState> emit) async {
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
      BankChargeAgreementSortRequested event, Emitter<BankChargeAgreementState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.bankChargeAgreements, event.sort));
    await _reload(emit);
  }

  Future<void> _reload(Emitter<BankChargeAgreementState> emit) async {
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
          emit(BankChargeAgreementActionFailure(
              searchCriterionRemoved(failure)));
          return _reload(emit);
        }
        emit(BankChargeAgreementActionFailure(failure));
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

  Future<void> _onEditPressed(BankChargeAgreementEditPressed event,
      Emitter<BankChargeAgreementState> emit) async {
    final shown = state;
    final turn = ++_turn;
    emit(shown is BankChargeAgreementListState
        ? _listState(items: shown.items, total: shown.total, loading: true)
        : _listState(loading: true));
    final result = await get(event.id);
    await result.fold(
      (failure) async {
        final current = state;
        emit(BankChargeAgreementActionFailure(failure));
        if (turn != _turn) {
          // algo mais novo aconteceu durante a leitura: só o aviso
          emit(current);
        } else if (shown is BankChargeAgreementListState && !shown.loading) {
          emit(shown);
        } else {
          await _reload(emit);
        }
      },
      (full) async {
        _editing = full;
        emit(BankChargeAgreementFormState(editing: full));
      },
    );
  }

  Future<void> _onSaveRequested(BankChargeAgreementSaveRequested event,
      Emitter<BankChargeAgreementState> emit) async {
    emit(BankChargeAgreementFormState(editing: _editing, saving: true));

    final result = event.editingId != null
        ? await put(event.editingId!, event.input)
        : (await post(event.input)).map((_) => unit);

    await result.fold(
      (failure) async {
        emit(BankChargeAgreementActionFailure(failure));
        // Mesmo editing → o form continua montado: preserva o que o
        // usuário digitou e permite ancorar o fields[] no campo.
        emit(BankChargeAgreementFormState(editing: _editing));
      },
      (_) async {
        emit(const BankChargeAgreementActionSuccess('register.saved'));
        await _reload(emit);
      },
    );
  }

  Future<void> _onDeleteRequested(BankChargeAgreementDeleteRequested event,
      Emitter<BankChargeAgreementState> emit) async {
    final result = await delete(event.id);
    await result.fold(
      (failure) async => emit(BankChargeAgreementActionFailure(failure)),
      (_) async {
        emit(const BankChargeAgreementActionSuccess('register.deleted'));
        await _reload(emit);
      },
    );
  }
}

import 'dart:async';

import 'package:core/core.dart';
import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entity/tax_rule_catalogs.dart';
import '../../domain/entity/tax_rule_draft.dart';
import '../../domain/entity/tax_rule_list_item.dart';
import '../../domain/usecase/tax_rule_delete.dart';
import '../../domain/usecase/tax_rule_get.dart';
import '../../domain/usecase/tax_rule_get_catalogs.dart';
import '../../domain/usecase/tax_rule_getlist.dart';
import '../../domain/usecase/tax_rule_post.dart';
import '../../domain/usecase/tax_rule_put.dart';

import '../../../../shared/search/search_criterion.dart';

part 'tax_rule_event.dart';
part 'tax_rule_state.dart';

/// Orquestra o CRUD de Regras de Tributação: alterna pesquisa ↔ formulário
/// e guarda o DRAFT da regra inteira (seletor + peças — molde carriers):
/// as abas editam fatias via TaxRuleDraftChanged e salvar é 1 evento com o
/// objeto completo. Os catálogos fiscais dos combos são buscados UMA vez
/// (GET /catalogs) e cacheados pelo tempo de vida do bloc.
class TaxRuleBloc extends Bloc<TaxRuleEvent, TaxRuleState> {
  TaxRuleBloc({
    required this.getlist,
    required this.get,
    required this.getCatalogs,
    required this.post,
    required this.put,
    required this.delete,
    required this.sortPreference,
  }) : super(const TaxRuleListState(loading: true)) {
    on<TaxRuleListRequested>(_onListRequested);
    on<TaxRuleSortRequested>(_onSortRequested);
    on<TaxRuleNewPressed>(_onNewPressed);
    on<TaxRuleEditPressed>(_onEditPressed);
    on<TaxRuleDraftChanged>(_onDraftChanged);
    on<TaxRuleBackToListPressed>((event, emit) => _reload(emit));
    on<TaxRuleSaveRequested>(_onSaveRequested);
    on<TaxRuleDeleteRequested>(_onDeleteRequested);
  }

  final TaxRuleGetlist getlist;
  final TaxRuleGet get;
  final TaxRuleGetCatalogs getCatalogs;
  final TaxRulePost post;
  final TaxRulePut put;
  final TaxRuleDelete delete;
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
      .sortOf(ListSortKeys.taxRules)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  TaxRuleListState _listState({
    List<TaxRuleListItem> items = const [],
    bool loading = false,
    int? total,
  }) =>
      TaxRuleListState(
        items: items,
        loading: loading,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  /// Cache dos combos fiscais (os catálogos centrais não mudam durante a
  /// sessão de cadastro).
  TaxRuleCatalogs? _catalogs;

  Future<void> _onListRequested(
      TaxRuleListRequested event, Emitter<TaxRuleState> emit) async {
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
      TaxRuleSortRequested event, Emitter<TaxRuleState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.taxRules, event.sort));
    await _reload(emit);
  }

  Future<void> _reload(Emitter<TaxRuleState> emit) async {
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
          emit(TaxRuleActionFailure(searchCriterionRemoved(failure)));
          return _reload(emit);
        }
        emit(TaxRuleActionFailure(failure));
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

  /// Garante os catálogos dos combos (uma chamada, cacheada). Sem eles o
  /// formulário não abre.
  Future<Either<Failure, TaxRuleCatalogs>> _ensureCatalogs() async {
    final cached = _catalogs;
    if (cached != null) return Right(cached);
    final result = await getCatalogs();
    return result.map((catalogs) => _catalogs = catalogs);
  }

  /// A lista à vista segue com as linhas e o total enquanto se lê o que o
  /// formulário precisa.
  void _emitReading(TaxRuleState shown, Emitter<TaxRuleState> emit) =>
      emit(shown is TaxRuleListState
          ? _listState(items: shown.items, total: shown.total, loading: true)
          : _listState(loading: true));

  /// O formulário não abriu: avisa e devolve a lista que estava à vista; se
  /// ela ainda carregava, carrega de novo.
  Future<void> _openFailed(
    Failure failure, {
    required TaxRuleState shown,
    required int turn,
    required Emitter<TaxRuleState> emit,
  }) async {
    final current = state;
    emit(TaxRuleActionFailure(failure));
    if (turn != _turn) {
      // algo mais novo aconteceu durante a leitura: só o aviso
      emit(current);
    } else if (shown is TaxRuleListState && !shown.loading) {
      emit(shown);
    } else {
      await _reload(emit);
    }
  }

  Future<void> _onNewPressed(
      TaxRuleNewPressed event, Emitter<TaxRuleState> emit) async {
    final shown = state;
    final turn = ++_turn;
    _emitReading(shown, emit);
    final productId = event.productId;
    final catalogs = await _ensureCatalogs();
    await catalogs.fold(
      (failure) => _openFailed(failure, shown: shown, turn: turn, emit: emit),
      (catalogs) async => emit(TaxRuleFormState(
        draft: productId == null
            ? const TaxRuleDraft()
            : TaxRuleDraft(
                selector: TaxRuleSelectorData(productId: '$productId')),
        creating: true,
        catalogs: catalogs,
      )),
    );
  }

  /// Edição: busca a regra COMPLETA (GET :id) antes de abrir o form; o
  /// nome do estado (exibição do lookup) vem da linha da lista — o GET :id
  /// devolve só o id.
  Future<void> _onEditPressed(
      TaxRuleEditPressed event, Emitter<TaxRuleState> emit) async {
    final shown = state;
    final turn = ++_turn;
    _emitReading(shown, emit);
    Future<void> failed(Failure failure) =>
        _openFailed(failure, shown: shown, turn: turn, emit: emit);
    final catalogs = await _ensureCatalogs();
    await catalogs.fold(failed, (catalogs) async {
      final result = await get(event.item.id);
      await result.fold(
        failed,
        (draft) async => emit(TaxRuleFormState(
          draft: draft.copyWith(
              selector: draft.selector
                  .copyWith(stateName: event.item.stateName ?? '')),
          creating: false,
          catalogs: catalogs,
        )),
      );
    });
  }

  /// As abas editam fatias do draft — o bloc só reemite o form atualizado.
  void _onDraftChanged(
      TaxRuleDraftChanged event, Emitter<TaxRuleState> emit) {
    final current = state;
    if (current is! TaxRuleFormState) return;
    emit(TaxRuleFormState(
      draft: event.draft,
      creating: current.creating,
      catalogs: current.catalogs,
    ));
  }

  Future<void> _onSaveRequested(
      TaxRuleSaveRequested event, Emitter<TaxRuleState> emit) async {
    final catalogs = _catalogs ?? const TaxRuleCatalogs();
    emit(TaxRuleFormState(
      draft: event.draft,
      creating: event.creating,
      catalogs: catalogs,
      saving: true,
    ));
    final result =
        event.creating ? await post(event.draft) : await put(event.draft);
    await result.fold(
      (failure) async {
        emit(TaxRuleActionFailure(failure));
        emit(TaxRuleFormState(
          draft: event.draft,
          creating: event.creating,
          catalogs: catalogs,
        ));
      },
      (_) async {
        emit(const TaxRuleActionSuccess('register.saved'));
        await _reload(emit);
      },
    );
  }

  Future<void> _onDeleteRequested(
      TaxRuleDeleteRequested event, Emitter<TaxRuleState> emit) async {
    final result = await delete(event.id);
    await result.fold(
      (failure) async => emit(TaxRuleActionFailure(failure)),
      (_) async {
        emit(const TaxRuleActionSuccess('register.deleted'));
        await _reload(emit);
      },
    );
  }
}

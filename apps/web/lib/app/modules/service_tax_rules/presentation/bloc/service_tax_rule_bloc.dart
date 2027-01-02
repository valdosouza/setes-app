import 'dart:async';

import 'package:core/core.dart';
import 'package:dartz/dartz.dart' show unit;
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entity/service_tax_rule_entity.dart';
import '../../domain/usecase/service_tax_rule_delete.dart';
import '../../domain/usecase/service_tax_rule_get.dart';
import '../../domain/usecase/service_tax_rule_getlist.dart';
import '../../domain/usecase/service_tax_rule_post.dart';
import '../../domain/usecase/service_tax_rule_put.dart';

import '../../../../shared/search/search_criterion.dart';

part 'service_tax_rule_event.dart';
part 'service_tax_rule_state.dart';

/// Orquestra as Regras de Tributação de Serviço: lista ↔ formulário. A
/// edição recarrega a regra (GET /:id); o filtro da tela é REMOTO
/// (?filter= — molde bank_accounts).
class ServiceTaxRuleBloc
    extends Bloc<ServiceTaxRuleEvent, ServiceTaxRuleState> {
  ServiceTaxRuleBloc({
    required this.getlist,
    required this.get,
    required this.post,
    required this.put,
    required this.delete,
    required this.sortPreference,
  }) : super(const ServiceTaxRuleListState(loading: true)) {
    on<ServiceTaxRuleListRequested>(_onListRequested);
    on<ServiceTaxRuleSortRequested>(_onSortRequested);
    on<ServiceTaxRuleNewPressed>((event, emit) {
      _turn++;
      _editing = null;
      emit(const ServiceTaxRuleFormState());
    });
    on<ServiceTaxRuleEditPressed>(_onEditPressed);
    on<ServiceTaxRuleBackToListPressed>((event, emit) => _reload(emit));
    on<ServiceTaxRuleSaveRequested>(_onSaveRequested);
    on<ServiceTaxRuleDeleteRequested>(_onDeleteRequested);
  }

  final ServiceTaxRuleGetlist getlist;
  final ServiceTaxRuleGet get;
  final ServiceTaxRulePost post;
  final ServiceTaxRulePut put;
  final ServiceTaxRuleDelete delete;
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
      .sortOf(ListSortKeys.serviceTaxRules)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  ServiceTaxRuleListState _listState({
    List<ServiceTaxRuleEntity> items = const [],
    bool loading = false,
    int? total,
  }) =>
      ServiceTaxRuleListState(
        items: items,
        loading: loading,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  /// Regra aberta no form (null = nova) — preserva o editing nos re-emits
  /// de saving/falha.
  ServiceTaxRuleEntity? _editing;

  Future<void> _onListRequested(ServiceTaxRuleListRequested event,
      Emitter<ServiceTaxRuleState> emit) async {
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
      ServiceTaxRuleSortRequested event, Emitter<ServiceTaxRuleState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.serviceTaxRules, event.sort));
    await _reload(emit);
  }

  Future<void> _reload(Emitter<ServiceTaxRuleState> emit) async {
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
          emit(ServiceTaxRuleActionFailure(searchCriterionRemoved(failure)));
          return _reload(emit);
        }
        emit(ServiceTaxRuleActionFailure(failure));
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

  Future<void> _onEditPressed(ServiceTaxRuleEditPressed event,
      Emitter<ServiceTaxRuleState> emit) async {
    final shown = state;
    final turn = ++_turn;
    emit(shown is ServiceTaxRuleListState
        ? _listState(items: shown.items, total: shown.total, loading: true)
        : _listState(loading: true));
    final result = await get(event.id);
    await result.fold(
      (failure) async {
        final current = state;
        emit(ServiceTaxRuleActionFailure(failure));
        if (turn != _turn) {
          // algo mais novo aconteceu durante a leitura: só o aviso
          emit(current);
        } else if (shown is ServiceTaxRuleListState && !shown.loading) {
          emit(shown);
        } else {
          await _reload(emit);
        }
      },
      (rule) async {
        _editing = rule;
        emit(ServiceTaxRuleFormState(editing: rule));
      },
    );
  }

  Future<void> _onSaveRequested(ServiceTaxRuleSaveRequested event,
      Emitter<ServiceTaxRuleState> emit) async {
    emit(ServiceTaxRuleFormState(editing: _editing, saving: true));

    final result = event.editingId != null
        ? await put(event.editingId!, event.input)
        : (await post(event.input)).map((_) => unit);

    await result.fold(
      (failure) async {
        emit(ServiceTaxRuleActionFailure(failure));
        // Mesmo editing → o form continua montado: preserva o que o
        // usuário digitou e permite ancorar o fields[] no campo.
        emit(ServiceTaxRuleFormState(editing: _editing));
      },
      (_) async {
        emit(const ServiceTaxRuleActionSuccess('register.saved'));
        await _reload(emit);
      },
    );
  }

  Future<void> _onDeleteRequested(ServiceTaxRuleDeleteRequested event,
      Emitter<ServiceTaxRuleState> emit) async {
    final result = await delete(event.id);
    await result.fold(
      // 409 SERVICE_TAX_RULE_IN_USE chega aqui — a ponte mostra a mensagem
      // e o form permanece aberto.
      (failure) async => emit(ServiceTaxRuleActionFailure(failure)),
      (_) async {
        emit(const ServiceTaxRuleActionSuccess('register.deleted'));
        await _reload(emit);
      },
    );
  }
}

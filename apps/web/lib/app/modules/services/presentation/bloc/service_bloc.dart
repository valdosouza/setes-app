import 'dart:async';

import 'package:core/core.dart';
import 'package:dartz/dartz.dart' show unit;
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entity/service_entity.dart';
import '../../domain/usecase/service_delete.dart';
import '../../domain/usecase/service_get.dart';
import '../../domain/usecase/service_getlist.dart';
import '../../domain/usecase/service_post.dart';
import '../../domain/usecase/service_price_lists_get.dart';
import '../../domain/usecase/service_put.dart';

import '../../../../shared/search/search_criterion.dart';

part 'service_event.dart';
part 'service_state.dart';

/// Orquestra o Cadastro de Serviços (prompt_modulo_services.md): lista ↔
/// formulário. A edição carrega o serviço COMPLETO (GET /:id, com a grade
/// de preços); o serviço novo carrega as tabelas de preço vivas para a
/// grade nascer com todas as linhas (D4/D7). Filtro REMOTO + paginação no
/// molde bank_accounts.
class ServiceBloc extends Bloc<ServiceEvent, ServiceState> {
  ServiceBloc({
    required this.getlist,
    required this.get,
    required this.getPriceLists,
    required this.post,
    required this.put,
    required this.delete,
    required this.sortPreference,
  }) : super(const ServiceListState(loading: true)) {
    on<ServiceListRequested>(_onListRequested);
    on<ServiceSortRequested>(_onSortRequested);
    on<ServiceNewPressed>(_onNewPressed);
    on<ServiceEditPressed>(_onEditPressed);
    on<ServiceBackToListPressed>((event, emit) => _reload(emit));
    on<ServiceSaveRequested>(_onSaveRequested);
    on<ServiceDeleteRequested>(_onDeleteRequested);
  }

  final ServiceGetlist getlist;
  final ServiceGet get;
  final ServicePriceListsGet getPriceLists;
  final ServicePost post;
  final ServicePut put;
  final ServiceDelete delete;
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
      .sortOf(ListSortKeys.services)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  ServiceListState _listState({
    List<ServiceListItem> items = const [],
    bool loading = false,
    int? total,
  }) =>
      ServiceListState(
        items: items,
        loading: loading,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  /// Serviço aberto no form (null = novo) + grade inicial — preservados nos
  /// re-emits de saving/falha (o form continua montado).
  ServiceFull? _editing;
  List<ServicePrice> _prices = const [];

  Future<void> _onListRequested(
      ServiceListRequested event, Emitter<ServiceState> emit) async {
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
      ServiceSortRequested event, Emitter<ServiceState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.services, event.sort));
    await _reload(emit);
  }

  Future<void> _reload(Emitter<ServiceState> emit) async {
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
          emit(ServiceActionFailure(searchCriterionRemoved(failure)));
          return _reload(emit);
        }
        emit(ServiceActionFailure(failure));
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

  List<ServiceListItem> get _currentItems {
    final current = state;
    return current is ServiceListState ? current.items : const [];
  }

  /// Novo: a grade da aba Preços precisa das tabelas vivas ANTES do form
  /// abrir. Falha na consulta não bloqueia o cadastro — o form abre com a
  /// grade vazia e a falha vai para a ponte.
  Future<void> _onNewPressed(
      ServiceNewPressed event, Emitter<ServiceState> emit) async {
    _turn++;
    emit(_listState(items: _currentItems, loading: true));
    final result = await getPriceLists();
    _editing = null;
    _prices = result.fold((_) => const [], (lists) => lists);
    result.fold(
      (failure) => emit(ServiceActionFailure(failure)),
      (_) {},
    );
    emit(ServiceFormState(prices: _prices));
  }

  Future<void> _onEditPressed(
      ServiceEditPressed event, Emitter<ServiceState> emit) async {
    final shown = state;
    final turn = ++_turn;
    emit(shown is ServiceListState
        ? _listState(items: shown.items, total: shown.total, loading: true)
        : _listState(loading: true));
    final result = await get(event.id);
    await result.fold(
      (failure) async {
        final current = state;
        emit(ServiceActionFailure(failure));
        if (turn != _turn) {
          // algo mais novo aconteceu durante a leitura: só o aviso
          emit(current);
        } else if (shown is ServiceListState && !shown.loading) {
          emit(shown);
        } else {
          await _reload(emit);
        }
      },
      (full) async {
        _editing = full;
        _prices = full.prices;
        emit(ServiceFormState(editing: full, prices: _prices));
      },
    );
  }

  Future<void> _onSaveRequested(
      ServiceSaveRequested event, Emitter<ServiceState> emit) async {
    emit(ServiceFormState(editing: _editing, prices: _prices, saving: true));

    final result = event.editingId != null
        ? await put(event.editingId!, event.input)
        : (await post(event.input)).map((_) => unit);

    await result.fold(
      (failure) async {
        emit(ServiceActionFailure(failure));
        // Mesmo editing/grade → o form continua montado: preserva o que o
        // usuário digitou e permite ancorar o fields[] no campo.
        emit(ServiceFormState(editing: _editing, prices: _prices));
      },
      (_) async {
        emit(const ServiceActionSuccess('register.saved'));
        await _reload(emit);
      },
    );
  }

  Future<void> _onDeleteRequested(
      ServiceDeleteRequested event, Emitter<ServiceState> emit) async {
    final result = await delete(event.id);
    await result.fold(
      (failure) async => emit(ServiceActionFailure(failure)),
      (_) async {
        emit(const ServiceActionSuccess('register.deleted'));
        await _reload(emit);
      },
    );
  }
}

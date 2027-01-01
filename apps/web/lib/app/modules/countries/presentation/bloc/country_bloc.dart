import 'dart:async';

import 'package:core/core.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entity/country_entity.dart';
import '../../domain/usecase/country_delete.dart';
import '../../domain/usecase/country_getlist.dart';
import '../../domain/usecase/country_post.dart';
import '../../domain/usecase/country_put.dart';

import '../../../../shared/search/search_criterion.dart';

part 'country_event.dart';
part 'country_state.dart';

/// Orquestra o CRUD de País: alterna pesquisa ↔ formulário e executa as
/// operações via usecases (ARQUITETURA_MODULOS.md — a fábrica Register* é
/// apresentação pura; sucesso/erro viram estados one-shot que a página
/// entrega à PONTE de feedback — Framework de Mensagens, piloto Onda A).
class CountryBloc extends Bloc<CountryEvent, CountryState> {
  CountryBloc({
    required this.getlist,
    required this.post,
    required this.put,
    required this.delete,
    required this.sortPreference,
  }) : super(const CountryListState(loading: true)) {
    on<CountryListRequested>(_onListRequested);
    on<CountrySortRequested>(_onSortRequested);
    on<CountryNewPressed>((event, emit) {
      _turn++;
      emit(const CountryFormState());
    });
    on<CountryEditPressed>((event, emit) {
      _turn++;
      emit(CountryFormState(editing: event.country));
    });
    on<CountryBackToListPressed>((event, emit) => _reload(emit));
    on<CountrySaveRequested>(_onSaveRequested);
    on<CountryDeleteRequested>(_onDeleteRequested);
  }

  final CountryGetlist getlist;
  final CountryPost post;
  final CountryPut put;
  final CountryDelete delete;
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
      .sortOf(ListSortKeys.countries)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  CountryListState _listState({
    List<CountryEntity> items = const [],
    bool loading = false,
    int? total,
  }) =>
      CountryListState(
        items: items,
        loading: loading,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  Future<void> _onListRequested(
      CountryListRequested event, Emitter<CountryState> emit) async {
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
      CountrySortRequested event, Emitter<CountryState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.countries, event.sort));
    await _reload(emit);
  }

  Future<void> _reload(Emitter<CountryState> emit) async {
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
          emit(CountryActionFailure(searchCriterionRemoved(failure)));
          return _reload(emit);
        }
        emit(CountryActionFailure(failure));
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
      CountrySaveRequested event, Emitter<CountryState> emit) async {
    emit(CountryFormState(
        editing: event.creating ? null : event.country, saving: true));
    final result = event.creating
        ? await post(event.country)
        : await put(event.country);
    await result.fold(
      (failure) async {
        emit(CountryActionFailure(failure));
        emit(CountryFormState(
            editing: event.creating ? null : event.country));
      },
      (_) async {
        emit(const CountryActionSuccess('register.saved'));
        await _reload(emit);
      },
    );
  }

  Future<void> _onDeleteRequested(
      CountryDeleteRequested event, Emitter<CountryState> emit) async {
    final result = await delete(event.id);
    await result.fold(
      (failure) async => emit(CountryActionFailure(failure)),
      (_) async {
        emit(const CountryActionSuccess('register.deleted'));
        await _reload(emit);
      },
    );
  }
}

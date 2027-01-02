import 'dart:async';

import 'package:core/core.dart';
import 'package:dartz/dartz.dart' show unit;
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entity/merchandise_entity.dart';
import '../../domain/usecase/merchandise_delete.dart';
import '../../domain/usecase/merchandise_get.dart';
import '../../domain/usecase/merchandise_getlist.dart';
import '../../domain/usecase/merchandise_links_get.dart';
import '../../domain/usecase/merchandise_post.dart';
import '../../domain/usecase/merchandise_price_lists_get.dart';
import '../../domain/usecase/merchandise_put.dart';

import '../../../../shared/search/search_criterion.dart';

part 'merchandise_event.dart';
part 'merchandise_state.dart';

/// Orquestra o Cadastro de Produtos — mercadoria (prompt_modulo_products.md
/// §10.1; PROD.E2.P2): lista ↔ formulário. A edição carrega a ficha COMPLETA
/// (GET /:id, com fiscal, unidade-base e grade) e as contagens do painel de
/// vínculos (GET /:id/links — PROD.E2.P4); o produto novo carrega as
/// tabelas de preço vivas para a
/// grade nascer com todas as linhas (D4/D7). Filtro REMOTO + paginação no
/// molde bank_accounts.
class MerchandiseBloc extends Bloc<MerchandiseEvent, MerchandiseState> {
  MerchandiseBloc({
    required this.getlist,
    required this.get,
    required this.getLinks,
    required this.getPriceLists,
    required this.post,
    required this.put,
    required this.delete,
    required this.sortPreference,
  }) : super(const MerchandiseListState(loading: true)) {
    on<MerchandiseListRequested>(_onListRequested);
    on<MerchandiseSortRequested>(_onSortRequested);
    on<MerchandiseNewPressed>(_onNewPressed);
    on<MerchandiseEditPressed>(_onEditPressed);
    on<MerchandiseBackToListPressed>((event, emit) => _reload(emit));
    on<MerchandiseSaveRequested>(_onSaveRequested);
    on<MerchandiseDeleteRequested>(_onDeleteRequested);
  }

  final MerchandiseGetlist getlist;
  final MerchandiseGet get;
  final MerchandiseLinksGet getLinks;
  final MerchandisePriceListsGet getPriceLists;
  final MerchandisePost post;
  final MerchandisePut put;
  final MerchandiseDelete delete;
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
      .sortOf(ListSortKeys.merchandise)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  MerchandiseListState _listState({
    List<MerchandiseListItem> items = const [],
    bool loading = false,
    int? total,
  }) =>
      MerchandiseListState(
        items: items,
        loading: loading,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  /// Produto aberto no form (null = novo) + grade inicial — preservados nos
  /// re-emits de saving/falha (o form continua montado).
  MerchandiseFull? _editing;
  List<MerchandisePrice> _prices = const [];

  /// Contagens do painel de vínculos do produto aberto (null = novo ou a
  /// contagem falhou — o cartão mostra "—" e a ficha abre mesmo assim).
  MerchandiseLinks? _links;

  Future<void> _onListRequested(
      MerchandiseListRequested event, Emitter<MerchandiseState> emit) async {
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
      MerchandiseSortRequested event, Emitter<MerchandiseState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.merchandise, event.sort));
    await _reload(emit);
  }

  Future<void> _reload(Emitter<MerchandiseState> emit) async {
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
          emit(MerchandiseActionFailure(searchCriterionRemoved(failure)));
          return _reload(emit);
        }
        emit(MerchandiseActionFailure(failure));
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

  List<MerchandiseListItem> get _currentItems {
    final current = state;
    return current is MerchandiseListState ? current.items : const [];
  }

  /// Novo: a grade da aba Preços precisa das tabelas vivas ANTES do form
  /// abrir. Falha na consulta não bloqueia o cadastro — o form abre com a
  /// grade vazia e a falha vai para a ponte.
  Future<void> _onNewPressed(
      MerchandiseNewPressed event, Emitter<MerchandiseState> emit) async {
    _turn++;
    emit(_listState(items: _currentItems, loading: true));
    final result = await getPriceLists();
    _editing = null;
    _links = null;
    _prices = result.fold((_) => const [], (lists) => lists);
    result.fold(
      (failure) => emit(MerchandiseActionFailure(failure)),
      (_) {},
    );
    emit(MerchandiseFormState(prices: _prices));
  }

  Future<void> _onEditPressed(
      MerchandiseEditPressed event, Emitter<MerchandiseState> emit) async {
    final shown = state;
    final turn = ++_turn;
    emit(shown is MerchandiseListState
        ? _listState(items: shown.items, total: shown.total, loading: true)
        : _listState(loading: true));
    // Ficha e contagens juntas; a contagem que falha não segura a ficha
    // (escolha 2 da ficha do PROD.E2.P4) — só a ficha decide se abre.
    final linksFuture = getLinks(event.id);
    final result = await get(event.id);
    final links = (await linksFuture).fold((_) => null, (l) => l);
    await result.fold(
      (failure) async {
        final current = state;
        emit(MerchandiseActionFailure(failure));
        if (turn != _turn) {
          // algo mais novo aconteceu durante a leitura: só o aviso
          emit(current);
        } else if (shown is MerchandiseListState && !shown.loading) {
          emit(shown);
        } else {
          await _reload(emit);
        }
      },
      (full) async {
        _editing = full;
        _prices = full.prices;
        _links = links;
        emit(MerchandiseFormState(
            editing: full, prices: _prices, links: _links));
      },
    );
  }

  Future<void> _onSaveRequested(
      MerchandiseSaveRequested event, Emitter<MerchandiseState> emit) async {
    emit(MerchandiseFormState(
        editing: _editing, prices: _prices, links: _links, saving: true));

    final result = event.editingId != null
        ? await put(event.editingId!, event.input)
        : (await post(event.input)).map((_) => unit);

    await result.fold(
      (failure) async {
        emit(MerchandiseActionFailure(failure));
        // Mesmo editing/grade → o form continua montado: preserva o que o
        // usuário digitou e permite ancorar o fields[] no campo.
        emit(MerchandiseFormState(
            editing: _editing, prices: _prices, links: _links));
      },
      (_) async {
        emit(const MerchandiseActionSuccess('register.saved'));
        await _reload(emit);
      },
    );
  }

  Future<void> _onDeleteRequested(
      MerchandiseDeleteRequested event, Emitter<MerchandiseState> emit) async {
    final result = await delete(event.id);
    await result.fold(
      (failure) async => emit(MerchandiseActionFailure(failure)),
      (_) async {
        emit(const MerchandiseActionSuccess('register.deleted'));
        await _reload(emit);
      },
    );
  }
}

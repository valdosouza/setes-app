import 'dart:async';

import 'package:core/core.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entity/object_salesman.dart';
import '../../domain/usecase/salesman_delete.dart';
import '../../domain/usecase/salesman_get.dart';
import '../../domain/usecase/salesman_getlist.dart';
import '../../domain/usecase/salesman_post.dart';
import '../../domain/usecase/salesman_put.dart';

import '../../../../shared/search/search_criterion.dart';

part 'salesman_event.dart';
part 'salesman_state.dart';

/// Orquestra o CRUD de Vendedor — Onda 2 da Entidade Única (D1): vendedor
/// é PROMOÇÃO de colaborador, então NÃO há cadeia fiscal aqui. O "novo"
/// chega como SalesmanPromotePressed (colaborador escolhido no lookup da
/// página); colaborador que já é vendedor → 409 DUP_ROLE com o id em
/// fields[0].message → one-shot SalesmanDuplicateRole (a página oferece
/// abrir em edição — padrão da casa).
class SalesmanBloc extends Bloc<SalesmanEvent, SalesmanBlocState> {
  SalesmanBloc({
    required this.getlist,
    required this.get,
    required this.post,
    required this.put,
    required this.delete,
    required this.sortPreference,
  }) : super(const SalesmanListState(loading: true)) {
    on<SalesmanListRequested>(_onListRequested);
    on<SalesmanSortRequested>(_onSortRequested);
    on<SalesmanPromotePressed>((event, emit) {
      _turn++;
      emit(SalesmanFormState(
          draft: ObjectSalesman(
            id: event.collaboratorId,
            nickTrade: event.collaboratorName,
          ),
          creating: true,
        ));
    });
    on<SalesmanEditPressed>(_onEditPressed);
    on<SalesmanDraftChanged>(_onDraftChanged);
    on<SalesmanBackToListPressed>((event, emit) => _reload(emit));
    on<SalesmanSaveRequested>(_onSaveRequested);
    on<SalesmanDeleteRequested>(_onDeleteRequested);
  }

  final SalesmanGetlist getlist;
  final SalesmanGet get;
  final SalesmanPost post;
  final SalesmanPut put;
  final SalesmanDelete delete;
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
      .sortOf(ListSortKeys.salesmen)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  SalesmanListState _listState({
    List<SalesmanListItem> items = const [],
    bool loading = false,
    int? total,
  }) =>
      SalesmanListState(
        items: items,
        loading: loading,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  Future<void> _onListRequested(
      SalesmanListRequested event, Emitter<SalesmanBlocState> emit) async {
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
      SalesmanSortRequested event, Emitter<SalesmanBlocState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.salesmen, event.sort));
    await _reload(emit);
  }

  Future<void> _reload(Emitter<SalesmanBlocState> emit) async {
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
          emit(SalesmanActionFailure(searchCriterionRemoved(failure)));
          return _reload(emit);
        }
        emit(SalesmanActionFailure(failure));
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

  /// Edição: identificação readonly + campos do papel (GET :id).
  Future<void> _onEditPressed(
      SalesmanEditPressed event, Emitter<SalesmanBlocState> emit) async {
    final shown = state;
    final turn = ++_turn;
    emit(shown is SalesmanListState
        ? _listState(items: shown.items, total: shown.total, loading: true)
        : _listState(loading: true));
    final result = await get(event.id);
    await result.fold(
      (failure) async {
        final current = state;
        emit(SalesmanActionFailure(failure));
        if (turn != _turn) {
          // algo mais novo aconteceu durante a leitura: só o aviso
          emit(current);
        } else if (shown is SalesmanListState && !shown.loading) {
          emit(shown);
        } else {
          await _reload(emit);
        }
      },
      (salesman) async =>
          emit(SalesmanFormState(draft: salesman, creating: false)),
    );
  }

  /// A página edita fatias do draft — o bloc só reemite o form atualizado.
  void _onDraftChanged(
      SalesmanDraftChanged event, Emitter<SalesmanBlocState> emit) {
    final current = state;
    if (current is! SalesmanFormState) return;
    emit(SalesmanFormState(draft: event.draft, creating: current.creating));
  }

  /// 409 de papel duplicado: erro CONHECIDO do catálogo (code == 'DUP_ROLE',
  /// R8 do Framework de Mensagens) — o id do registro existente vem em
  /// fields[0].message (contrato dos módulos de papel na API).
  int? _duplicateRoleId(Failure failure) {
    if (failure.code != 'DUP_ROLE') return null;
    final idText = failure.fieldMessage('id');
    return idText != null ? int.tryParse(idText) : null;
  }

  Future<void> _onSaveRequested(
      SalesmanSaveRequested event, Emitter<SalesmanBlocState> emit) async {
    emit(SalesmanFormState(
        draft: event.draft, creating: event.creating, saving: true));

    void onFailure(Failure failure) {
      final existingId = _duplicateRoleId(failure);
      if (existingId != null) {
        emit(SalesmanDuplicateRole(existingId));
      } else {
        emit(SalesmanActionFailure(failure));
      }
      emit(SalesmanFormState(draft: event.draft, creating: event.creating));
    }

    if (event.creating) {
      final result = await post(event.draft);
      await result.fold(
        (failure) async => onFailure(failure),
        (_) async {
          emit(const SalesmanActionSuccess('register.saved'));
          await _reload(emit);
        },
      );
    } else {
      final result = await put(event.draft);
      await result.fold(
        (failure) async => onFailure(failure),
        (_) async {
          emit(const SalesmanActionSuccess('register.saved'));
          await _reload(emit);
        },
      );
    }
  }

  Future<void> _onDeleteRequested(
      SalesmanDeleteRequested event, Emitter<SalesmanBlocState> emit) async {
    final result = await delete(event.id);
    await result.fold(
      (failure) async => emit(SalesmanActionFailure(failure)),
      (_) async {
        emit(const SalesmanActionSuccess('register.deleted'));
        await _reload(emit);
      },
    );
  }
}

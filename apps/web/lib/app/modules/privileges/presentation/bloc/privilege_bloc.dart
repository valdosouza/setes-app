import 'dart:async';

import 'package:core/core.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entity/privilege_entity.dart';
import '../../domain/usecase/privilege_delete.dart';
import '../../domain/usecase/privilege_getlist.dart';
import '../../domain/usecase/privilege_post.dart';
import '../../domain/usecase/privilege_put.dart';

import '../../../../shared/search/search_criterion.dart';

part 'privilege_event.dart';
part 'privilege_state.dart';

/// Orquestra o CRUD de Privilégio: alterna pesquisa ↔ formulário e executa
/// as operações via usecases (ARQUITETURA_MODULOS.md — a fábrica Register*
/// é apresentação pura; sucesso/erro viram estados one-shot que a página
/// entrega à PONTE de feedback — Framework de Mensagens, Onda B).
class PrivilegeBloc extends Bloc<PrivilegeEvent, PrivilegeState> {
  PrivilegeBloc({
    required this.getlist,
    required this.post,
    required this.put,
    required this.delete,
    required this.sortPreference,
  }) : super(const PrivilegeListState(loading: true)) {
    on<PrivilegeListRequested>(_onListRequested);
    on<PrivilegeSortRequested>(_onSortRequested);
    on<PrivilegeNewPressed>((event, emit) {
      _turn++;
      emit(const PrivilegeFormState());
    });
    on<PrivilegeEditPressed>((event, emit) {
      _turn++;
      emit(PrivilegeFormState(editing: event.privilege));
    });
    on<PrivilegeBackToListPressed>((event, emit) => _reload(emit));
    on<PrivilegeSaveRequested>(_onSaveRequested);
    on<PrivilegeDeleteRequested>(_onDeleteRequested);
  }

  final PrivilegeGetlist getlist;
  final PrivilegePost post;
  final PrivilegePut put;
  final PrivilegeDelete delete;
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
      .sortOf(ListSortKeys.privileges)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  PrivilegeListState _listState({
    List<PrivilegeEntity> items = const [],
    bool loading = false,
    int? total,
  }) =>
      PrivilegeListState(
        items: items,
        loading: loading,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  Future<void> _onListRequested(
      PrivilegeListRequested event, Emitter<PrivilegeState> emit) async {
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
      PrivilegeSortRequested event, Emitter<PrivilegeState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.privileges, event.sort));
    await _reload(emit);
  }

  Future<void> _reload(Emitter<PrivilegeState> emit) async {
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
          emit(PrivilegeActionFailure(searchCriterionRemoved(failure)));
          return _reload(emit);
        }
        emit(PrivilegeActionFailure(failure));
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
      PrivilegeSaveRequested event, Emitter<PrivilegeState> emit) async {
    emit(PrivilegeFormState(
        editing: event.creating ? null : event.privilege, saving: true));
    final result = event.creating
        ? await post(event.privilege)
        : await put(event.privilege);
    await result.fold(
      (failure) async {
        emit(PrivilegeActionFailure(failure));
        emit(PrivilegeFormState(
            editing: event.creating ? null : event.privilege));
      },
      (_) async {
        emit(const PrivilegeActionSuccess('register.saved'));
        await _reload(emit);
      },
    );
  }

  Future<void> _onDeleteRequested(
      PrivilegeDeleteRequested event, Emitter<PrivilegeState> emit) async {
    final result = await delete(event.id);
    await result.fold(
      (failure) async => emit(PrivilegeActionFailure(failure)),
      (_) async {
        emit(const PrivilegeActionSuccess('register.deleted'));
        await _reload(emit);
      },
    );
  }
}

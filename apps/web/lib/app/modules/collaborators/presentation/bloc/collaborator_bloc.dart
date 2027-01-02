import 'dart:async';

import 'package:core/core.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entity/object_collaborator.dart';
import '../../domain/usecase/collaborator_delete.dart';
import '../../domain/usecase/collaborator_get.dart';
import '../../domain/usecase/collaborator_getlist.dart';
import '../../domain/usecase/collaborator_post.dart';
import '../../domain/usecase/collaborator_put.dart';

import '../../../../shared/search/search_criterion.dart';

part 'collaborator_event.dart';
part 'collaborator_state.dart';

/// Orquestra o CRUD de Colaborador: alterna pesquisa ↔ formulário e guarda
/// o DRAFT do ObjectCollaborator inteiro (skill cadastro-entidade-fiscal.md)
/// — as abas editam fatias via onChanged (CollaboratorDraftChanged) e salvar
/// é 1 evento com o objeto completo.
///
/// Mesmo desenho do CustomerBloc: POST com reused=true vira SnackBar
/// informativo; 409 de papel duplicado (fields[0].field == 'id') vira o
/// one-shot CollaboratorDuplicateRole — a página oferece abrir em edição.
class CollaboratorBloc extends Bloc<CollaboratorEvent, CollaboratorBlocState> {
  CollaboratorBloc({
    required this.getlist,
    required this.get,
    required this.post,
    required this.put,
    required this.delete,
    required this.sortPreference,
  }) : super(const CollaboratorListState(loading: true)) {
    on<CollaboratorListRequested>(_onListRequested);
    on<CollaboratorSortRequested>(_onSortRequested);
    on<CollaboratorNewPressed>((event, emit) {
      _turn++;
      emit(const
        CollaboratorFormState(draft: ObjectCollaborator(), creating: true));
    });
    on<CollaboratorEditPressed>(_onEditPressed);
    on<CollaboratorDraftChanged>(_onDraftChanged);
    on<CollaboratorBackToListPressed>((event, emit) => _reload(emit));
    on<CollaboratorSaveRequested>(_onSaveRequested);
    on<CollaboratorDeleteRequested>(_onDeleteRequested);
  }

  final CollaboratorGetlist getlist;
  final CollaboratorGet get;
  final CollaboratorPost post;
  final CollaboratorPut put;
  final CollaboratorDelete delete;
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
      .sortOf(ListSortKeys.collaborators)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  CollaboratorListState _listState({
    List<CollaboratorListItem> items = const [],
    bool loading = false,
    int? total,
  }) =>
      CollaboratorListState(
        items: items,
        loading: loading,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  Future<void> _onListRequested(
      CollaboratorListRequested event, Emitter<CollaboratorBlocState> emit) async {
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
      CollaboratorSortRequested event, Emitter<CollaboratorBlocState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.collaborators, event.sort));
    await _reload(emit);
  }

  Future<void> _reload(Emitter<CollaboratorBlocState> emit) async {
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
          emit(CollaboratorActionFailure(searchCriterionRemoved(failure)));
          return _reload(emit);
        }
        emit(CollaboratorActionFailure(failure));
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

  /// Edição: busca o objeto COMPLETO (GET :id) antes de abrir o form.
  Future<void> _onEditPressed(
      CollaboratorEditPressed event, Emitter<CollaboratorBlocState> emit) async {
    final shown = state;
    final turn = ++_turn;
    emit(shown is CollaboratorListState
        ? _listState(items: shown.items, total: shown.total, loading: true)
        : _listState(loading: true));
    final result = await get(event.id);
    await result.fold(
      (failure) async {
        final current = state;
        emit(CollaboratorActionFailure(failure));
        if (turn != _turn) {
          // algo mais novo aconteceu durante a leitura: só o aviso
          emit(current);
        } else if (shown is CollaboratorListState && !shown.loading) {
          emit(shown);
        } else {
          await _reload(emit);
        }
      },
      (collaborator) async =>
          emit(CollaboratorFormState(draft: collaborator, creating: false)),
    );
  }

  /// As abas editam fatias do draft — o bloc só reemite o form atualizado.
  void _onDraftChanged(
      CollaboratorDraftChanged event, Emitter<CollaboratorBlocState> emit) {
    final current = state;
    if (current is! CollaboratorFormState) return;
    emit(CollaboratorFormState(draft: event.draft, creating: current.creating));
  }

  /// 409 de papel duplicado: erro CONHECIDO do catálogo (code == 'DUP_ROLE',
  /// R8 do Framework de Mensagens) — o id do registro existente vem em
  /// fields[0].message (contrato dos módulos da cadeia fiscal na API).
  int? _duplicateRoleId(Failure failure) {
    if (failure.code != 'DUP_ROLE') return null;
    final idText = failure.fieldMessage('id');
    return idText != null ? int.tryParse(idText) : null;
  }

  Future<void> _onSaveRequested(
      CollaboratorSaveRequested event, Emitter<CollaboratorBlocState> emit) async {
    emit(CollaboratorFormState(
        draft: event.draft, creating: event.creating, saving: true));

    void onFailure(Failure failure) {
      final existingId = _duplicateRoleId(failure);
      if (existingId != null) {
        emit(CollaboratorDuplicateRole(existingId));
      } else {
        emit(CollaboratorActionFailure(failure));
      }
      emit(CollaboratorFormState(draft: event.draft, creating: event.creating));
    }

    if (event.creating) {
      final result = await post(event.draft);
      await result.fold(
        (failure) async => onFailure(failure),
        (postResult) async {
          // reused = a API reaproveitou entity existente (decisões 1 e 9).
          emit(CollaboratorActionSuccess(postResult.reused
              ? 'forms.collaborator.reusedEntity'
              : 'register.saved'));
          await _reload(emit);
        },
      );
    } else {
      final result = await put(event.draft);
      await result.fold(
        (failure) async => onFailure(failure),
        (_) async {
          emit(const CollaboratorActionSuccess('register.saved'));
          await _reload(emit);
        },
      );
    }
  }

  Future<void> _onDeleteRequested(
      CollaboratorDeleteRequested event, Emitter<CollaboratorBlocState> emit) async {
    final result = await delete(event.id);
    await result.fold(
      (failure) async => emit(CollaboratorActionFailure(failure)),
      (_) async {
        emit(const CollaboratorActionSuccess('register.deleted'));
        await _reload(emit);
      },
    );
  }
}

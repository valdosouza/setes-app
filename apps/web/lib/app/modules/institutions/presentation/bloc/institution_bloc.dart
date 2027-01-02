import 'dart:async';

import 'package:core/core.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entity/object_institution.dart';
import '../../domain/entity/onboarding_failure.dart';
import '../../domain/usecase/institution_delete.dart';
import '../../domain/usecase/institution_get.dart';
import '../../domain/usecase/institution_getlist.dart';
import '../../domain/usecase/institution_post.dart';
import '../../domain/usecase/institution_put.dart';

import '../../../../shared/search/search_criterion.dart';

part 'institution_event.dart';
part 'institution_state.dart';

/// Orquestra o CRUD de Estabelecimento: alterna pesquisa ↔ formulário e
/// guarda o DRAFT do ObjectInstitution inteiro (skill
/// cadastro-entidade-fiscal.md) — as abas editam fatias via onChanged
/// (InstitutionDraftChanged) e salvar é 1 evento com o objeto completo.
class InstitutionBloc extends Bloc<InstitutionEvent, InstitutionBlocState> {
  InstitutionBloc({
    required this.getlist,
    required this.get,
    required this.post,
    required this.put,
    required this.delete,
    required this.sortPreference,
  }) : super(const InstitutionListState(loading: true)) {
    on<InstitutionListRequested>(_onListRequested);
    on<InstitutionSortRequested>(_onSortRequested);
    on<InstitutionNewPressed>((event, emit) {
      _turn++;
      emit(const InstitutionFormState(
            draft: ObjectInstitution(), creating: true));
    });
    on<InstitutionEditPressed>(_onEditPressed);
    on<InstitutionDraftChanged>(_onDraftChanged);
    on<InstitutionBackToListPressed>((event, emit) => _reload(emit));
    on<InstitutionSaveRequested>(_onSaveRequested);
    on<InstitutionDeleteRequested>(_onDeleteRequested);
  }

  final InstitutionGetlist getlist;
  final InstitutionGet get;
  final InstitutionPost post;
  final InstitutionPut put;
  final InstitutionDelete delete;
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
      .sortOf(ListSortKeys.institutions)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  InstitutionListState _listState({
    List<InstitutionListItem> items = const [],
    bool loading = false,
    int? total,
  }) =>
      InstitutionListState(
        items: items,
        loading: loading,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  Future<void> _onListRequested(
      InstitutionListRequested event, Emitter<InstitutionBlocState> emit) async {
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
      InstitutionSortRequested event, Emitter<InstitutionBlocState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.institutions, event.sort));
    await _reload(emit);
  }

  Future<void> _reload(Emitter<InstitutionBlocState> emit) async {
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
          emit(InstitutionActionFailure(searchCriterionRemoved(failure)));
          return _reload(emit);
        }
        emit(InstitutionActionFailure(failure));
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
      InstitutionEditPressed event, Emitter<InstitutionBlocState> emit) async {
    final shown = state;
    final turn = ++_turn;
    emit(shown is InstitutionListState
        ? _listState(items: shown.items, total: shown.total, loading: true)
        : _listState(loading: true));
    final result = await get(event.id);
    await result.fold(
      (failure) async {
        final current = state;
        emit(InstitutionActionFailure(failure));
        if (turn != _turn) {
          // algo mais novo aconteceu durante a leitura: só o aviso
          emit(current);
        } else if (shown is InstitutionListState && !shown.loading) {
          emit(shown);
        } else {
          await _reload(emit);
        }
      },
      (institution) async =>
          emit(InstitutionFormState(draft: institution, creating: false)),
    );
  }

  /// As abas editam fatias do draft — o bloc só reemite o form atualizado.
  void _onDraftChanged(
      InstitutionDraftChanged event, Emitter<InstitutionBlocState> emit) {
    final current = state;
    if (current is! InstitutionFormState) return;
    emit(InstitutionFormState(draft: event.draft, creating: current.creating));
  }

  Future<void> _onSaveRequested(
      InstitutionSaveRequested event, Emitter<InstitutionBlocState> emit) async {
    emit(InstitutionFormState(
        draft: event.draft, creating: event.creating, saving: true));
    final result = event.creating
        ? await post(event.draft)
        : await put(event.draft);
    await result.fold(
      (failure) async {
        emit(InstitutionActionFailure(failure));
        // AUTH.E3.P3: o onboarding parou depois de criado o estabelecimento — ele existe (inativo). Abre a EDIÇÃO dele; nunca
        // refaz o POST (daria 409 de schema). Sem ler o criado, volta à lista (ele aparece nela, inativo).
        if (failure is OnboardingFailure) {
          final created = await get(failure.institutionId);
          await created.fold(
            (_) => _reload(emit),
            (institution) async => emit(InstitutionFormState(draft: institution, creating: false)),
          );
          return;
        }
        emit(InstitutionFormState(draft: event.draft, creating: event.creating));
      },
      (_) async {
        emit(const InstitutionActionSuccess('register.saved'));
        await _reload(emit);
      },
    );
  }

  Future<void> _onDeleteRequested(
      InstitutionDeleteRequested event, Emitter<InstitutionBlocState> emit) async {
    final result = await delete(event.id);
    await result.fold(
      (failure) async => emit(InstitutionActionFailure(failure)),
      (_) async {
        emit(const InstitutionActionSuccess('register.deleted'));
        await _reload(emit);
      },
    );
  }
}
